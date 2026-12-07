# STM32F103C8T6 定时器（TIM）、PWM、输入捕获与编码器接口

> 覆盖 TIM 时基单元、PWM 输出、输入捕获测频、PWMI 测占空比、编码器接口。全部为标准库代码范式。

## 一、定时器资源

| 定时器 | 类型 | 总线 | 位宽 | 通道 | 特殊功能 |
|---|---|---|---|---|---|
| TIM1 | 高级 | APB2 | 16 位 | 4 + 互补 | 死区、刹车、重复计数器 |
| TIM2 | 通用 | APB1 | 16 位 | 4 | 基本功能 |
| TIM3 | 通用 | APB1 | 16 位 | 4 | 基本功能 |
| TIM4 | 通用 | APB1 | 16 位 | 4 | 基本功能 |
| SysTick | 内核 | — | 24 位 | — | 系统滴答、延时 |

> ⚠️ STM32F103C8T6 **没有** TIM5/6/7/8（那是大容量型号才有的）。

### 1.1 时钟频率

- TIM1 挂在 APB2（PCLK2 = 72MHz），**APB2 预分频=1，所以 TIM1 时钟 = 72MHz**
- TIM2/3/4 挂在 APB1（PCLK1 = 36MHz），**APB1 预分频=2，所以 TIM2~4 时钟 = 72MHz**（APB1 分频≠1 时定时器时钟 ×2）

```c
// 代码里可以这样取
RCC_GetClocksFreq(&RCC_Clocks);
// RCC_Clocks.PCLK1_Frequency = 36000000
// RCC_Clocks.PCLK2_Frequency = 72000000
```

## 二、定时器内部定时（时基单元）

### 2.1 三个核心寄存器

| 寄存器 | 作用 |
|---|---|
| PSC（预分频器） | 对时钟源分频，实际分频 = PSC + 1 |
| CNT（计数器） | 当前计数值 |
| ARR（自动重装） | 计数上限，溢出后回 0 并产生更新事件 |

**定时时间公式**：
```
T = (PSC + 1) × (ARR + 1) / TIM_CLK
频率 f = TIM_CLK / ((PSC + 1) × (ARR + 1))
```

例：TIM2 时钟 72MHz，要 1ms 中断：
- 取 PSC = 7200 - 1 = 7199 → 分频后 10kHz（0.1ms 一个计数）
- 取 ARR = 100 - 1 = 99 → 0.1ms × 100 = 10ms ❌
- 改 ARR = 10 - 1 = 9 → 0.1ms × 10 = 1ms ✓

### 2.2 定时中断完整模板

```c
void Timer_Init(void)
{
    TIM_TimeBaseInitTypeDef TIM_TimeBaseInitStructure;
    NVIC_InitTypeDef        NVIC_InitStructure;

    // 1. 开 TIM2 时钟（APB1）
    RCC_APB1PeriphClockCmd(RCC_APB1Periph_TIM2, ENABLE);

    // 2. 选择时钟源（默认内部时钟，可省略）
    TIM_InternalClockConfig(TIM2);

    // 3. 时基单元配置：72MHz / 7200 = 10kHz，计 10000 次 = 1s
    TIM_TimeBaseInitStructure.TIM_ClockDivision     = TIM_CKD_DIV1;
    TIM_TimeBaseInitStructure.TIM_CounterMode       = TIM_CounterMode_Up;
    TIM_TimeBaseInitStructure.TIM_Period            = 10000 - 1;  // ARR
    TIM_TimeBaseInitStructure.TIM_Prescaler         = 7200 - 1;   // PSC
    TIM_TimeBaseInitStructure.TIM_RepetitionCounter = 0;
    TIM_TimeBaseInit(TIM2, &TIM_TimeBaseInitStructure);

    // 4. 清除初始化产生的更新标志（否则一开中断就立刻进一次）
    TIM_ClearFlag(TIM2, TIM_FLAG_Update);
    // 5. 使能更新中断
    TIM_ITConfig(TIM2, TIM_IT_Update, ENABLE);

    // 6. NVIC
    NVIC_InitStructure.NVIC_IRQChannel                   = TIM2_IRQn;
    NVIC_InitStructure.NVIC_IRQChannelPreemptionPriority = 2;
    NVIC_InitStructure.NVIC_IRQChannelSubPriority        = 1;
    NVIC_InitStructure.NVIC_IRQChannelCmd                = ENABLE;
    NVIC_Init(&NVIC_InitStructure);

    // 7. 启动定时器
    TIM_Cmd(TIM2, ENABLE);
}

void TIM2_IRQHandler(void)
{
    if (TIM_GetITStatus(TIM2, TIM_IT_Update) == SET) {
        // 业务逻辑
        TIM_ClearITPendingBit(TIM2, TIM_IT_Update);
    }
}
```

> ⚠️ **必须 `TIM_ClearFlag(TIM2, TIM_FLAG_Update)`**。`TIM_TimeBaseInit` 会产生一次更新事件置位标志，不清的话一开中断立刻进一次。

### 2.3 定时器外部时钟（ETR）

江协例程：PA0 接外部方波，用 TIM2_ETR 计数。

```c
void Timer_Init(void)
{
    TIM_TimeBaseInitTypeDef TIM_TimeBaseInitStructure;
    GPIO_InitTypeDef        GPIO_InitStructure;

    RCC_APB1PeriphClockCmd(RCC_APB1Periph_TIM2, ENABLE);
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOA, ENABLE);

    // PA0 上拉输入（TIM2_ETR 默认引脚）
    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_IPU;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_0;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOA, &GPIO_InitStructure);

    // 关键：选择外部时钟模式 2（ETR 引脚）
    TIM_ETRClockMode2Config(TIM2, TIM_ExtTRGPSC_OFF,
                            TIM_ExtTRGPolarity_NonInverted, 0x0F);

    TIM_TimeBaseInitStructure.TIM_ClockDivision     = TIM_CKD_DIV1;
    TIM_TimeBaseInitStructure.TIM_CounterMode       = TIM_CounterMode_Up;
    TIM_TimeBaseInitStructure.TIM_Period            = 10 - 1;
    TIM_TimeBaseInitStructure.TIM_Prescaler         = 1 - 1;
    TIM_TimeBaseInitStructure.TIM_RepetitionCounter = 0;
    TIM_TimeBaseInit(TIM2, &TIM_TimeBaseInitStructure);

    TIM_ClearFlag(TIM2, TIM_FLAG_Update);
    TIM_ITConfig(TIM2, TIM_IT_Update, ENABLE);
    // ... NVIC ...
    TIM_Cmd(TIM2, ENABLE);
}
```

## 三、PWM 输出

### 3.1 原理

- 定时器向上计数，CNT 从 0 计到 ARR
- CNT < CCR → 输出有效电平；CNT ≥ CCR → 输出无效电平
- 占空比 = CCR / (ARR + 1)
- PWM 频率 = TIM_CLK / ((PSC + 1) × (ARR + 1))

### 3.2 PWM 驱动 LED（呼吸灯）

```c
void PWM_Init(void)
{
    GPIO_InitTypeDef        GPIO_InitStructure;
    TIM_TimeBaseInitTypeDef TIM_TimeBaseInitStructure;
    TIM_OCInitTypeDef       TIM_OCInitStructure;

    RCC_APB1PeriphClockCmd(RCC_APB1Periph_TIM2, ENABLE);
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOA, ENABLE);

    // PA0 复用推挽（TIM2_CH1）
    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_AF_PP;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_0;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOA, &GPIO_InitStructure);

    // 时基：72MHz / 720 = 100kHz，计 100 次 = 1kHz PWM
    TIM_InternalClockConfig(TIM2);
    TIM_TimeBaseInitStructure.TIM_ClockDivision     = TIM_CKD_DIV1;
    TIM_TimeBaseInitStructure.TIM_CounterMode       = TIM_CounterMode_Up;
    TIM_TimeBaseInitStructure.TIM_Period            = 100 - 1;   // ARR
    TIM_TimeBaseInitStructure.TIM_Prescaler         = 720 - 1;   // PSC
    TIM_TimeBaseInitStructure.TIM_RepetitionCounter = 0;
    TIM_TimeBaseInit(TIM2, &TIM_TimeBaseInitStructure);

    // 输出比较配置
    TIM_OCStructInit(&TIM_OCInitStructure);            // 先给默认值，避免未初始化字段
    TIM_OCInitStructure.TIM_OCMode      = TIM_OCMode_PWM1;
    TIM_OCInitStructure.TIM_OCPolarity  = TIM_OCPolarity_High;
    TIM_OCInitStructure.TIM_OutputState = TIM_OutputState_Enable;
    TIM_OCInitStructure.TIM_Pulse       = 0;           // CCR 初值
    TIM_OC1Init(TIM2, &TIM_OCInitStructure);

    TIM_Cmd(TIM2, ENABLE);
}

void PWM_SetCompare1(uint16_t Compare)
{
    TIM_SetCompare1(TIM2, Compare);   // 0~100 对应 0%~100% 占空比
}
```

### 3.3 PWM 驱动舵机（50Hz，0.5~2.5ms 脉宽）

```c
void Servo_Init(void)
{
    // ... 同上，但时基改为 50Hz ...
    // 72MHz / 720 = 100kHz，计 20000 次 = 50Hz（20ms 周期）
    TIM_TimeBaseInitStructure.TIM_Period    = 20000 - 1;   // ARR
    TIM_TimeBaseInitStructure.TIM_Prescaler = 720 - 1;     // PSC
    // ...
    // 角度映射：0°→500, 90°→1500, 180°→2500（对应 0.5ms/1.5ms/2.5ms）
}

void Servo_SetAngle(float Angle)
{
    // Angle: 0~180
    PWM_SetCompare1((uint16_t)(Angle / 180 * 2000 + 500));
}
```

### 3.4 PWM 驱动直流电机（TB6612）

```c
// PA2 → TIM2_CH3 → TB6612 PWMA
// PB12/PB13 → 方向控制 AIN1/AIN2
void Motor_SetSpeed(int8_t Speed)
{
    if (Speed >= 0) {
        GPIO_SetBits(GPIOB, GPIO_Pin_12);      // AIN1 = 1
        GPIO_ResetBits(GPIOB, GPIO_Pin_13);    // AIN2 = 0
        PWM_SetCompare3(Speed);                 // 0~100
    } else {
        GPIO_ResetBits(GPIOB, GPIO_Pin_12);
        GPIO_SetBits(GPIOB, GPIO_Pin_13);
        PWM_SetCompare3(-Speed);
    }
}
```

### 3.5 高级定时器 TIM1 的特殊要求

> ⚠️ TIM1/TIM8 是高级定时器，**必须调用 `TIM_CtrlPWMOutputs(TIM1, ENABLE)`**，否则没有输出。通用定时器不需要。

```c
TIM_OCInitStructure.TIM_OCMode      = TIM_OCMode_PWM1;
TIM_OCInitStructure.TIM_OutputState = TIM_OutputState_Enable;
TIM_OCInitStructure.TIM_OutputNState = TIM_OutputNState_Disable;
TIM_OCInitStructure.TIM_Pulse       = 0;
TIM_OCInitStructure.TIM_OCPolarity  = TIM_OCPolarity_High;
TIM_OCInitStructure.TIM_OCNPolarity = TIM_OCNPolarity_High;
TIM_OCInitStructure.TIM_OCIdleState = TIM_OCIdleState_Reset;
TIM_OCInitStructure.TIM_OCNIdleState = TIM_OCNIdleState_Reset;
TIM_OC1Init(TIM1, &TIM_OCInitStructure);

TIM_CtrlPWMOutputs(TIM1, ENABLE);   // ⚠️ 高级定时器必须
TIM_Cmd(TIM1, ENABLE);
```

## 四、输入捕获测频率

### 4.1 原理

- 通道配置为输入捕获，上升沿捕获
- 第一次捕获记录 CCR1，清零计数器
- 第二次捕获读 CCR1，两次差值即一个周期
- 频率 = TIM_CLK / ((PSC+1) × 差值)

### 4.2 代码模板

```c
uint16_t IC_Value1 = 0, IC_Value2 = 0;

void IC_Init(void)
{
    GPIO_InitTypeDef        GPIO_InitStructure;
    TIM_TimeBaseInitTypeDef TIM_TimeBaseInitStructure;
    TIM_ICInitTypeDef       TIM_ICInitStructure;

    RCC_APB1PeriphClockCmd(RCC_APB1Periph_TIM3, ENABLE);
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOA, ENABLE);

    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_IPU;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_6;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOA, &GPIO_InitStructure);

    TIM_InternalClockConfig(TIM3);
    TIM_TimeBaseInitStructure.TIM_ClockDivision     = TIM_CKD_DIV1;
    TIM_TimeBaseInitStructure.TIM_CounterMode       = TIM_CounterMode_Up;
    TIM_TimeBaseInitStructure.TIM_Period            = 65536 - 1;  // 最大
    TIM_TimeBaseInitStructure.TIM_Prescaler         = 72 - 1;     // 72MHz/72 = 1MHz
    TIM_TimeBaseInitStructure.TIM_RepetitionCounter = 0;
    TIM_TimeBaseInit(TIM3, &TIM_TimeBaseInitStructure);

    TIM_ICInitStructure.TIM_Channel     = TIM_Channel_1;
    TIM_ICInitStructure.TIM_ICFilter    = 0x0F;
    TIM_ICInitStructure.TIM_ICPolarity  = TIM_ICPolarity_Rising;
    TIM_ICInitStructure.TIM_ICPrescaler = TIM_ICPSC_DIV1;
    TIM_ICInitStructure.TIM_ICSelection = TIM_ICSelection_DirectTI;
    TIM_ICInit(TIM3, &TIM_ICInitStructure);

    TIM_ITConfig(TIM3, TIM_IT_CC1, ENABLE);
    // ... NVIC: TIM3_IRQn ...
    TIM_Cmd(TIM3, ENABLE);
}

void TIM3_IRQHandler(void)
{
    static uint8_t first = 1;
    if (TIM_GetITStatus(TIM3, TIM_IT_CC1) == SET) {
        if (first) {
            IC_Value1 = TIM_GetCapture1(TIM3);
            TIM_SetCounter(TIM3, 0);
            first = 0;
        } else {
            IC_Value2 = TIM_GetCapture1(TIM3);
            // 频率 = 1MHz / 差值
        }
        TIM_ClearITPendingBit(TIM3, TIM_IT_CC1);
    }
}
```

## 五、PWMI 模式测频率和占空比

- CH1 上升沿捕获（测周期），CH2 下降沿捕获（测高电平时间）
- 占空比 = 高电平时间 / 周期

```c
// CH1 直连（Rising），CH2 交叉（Falling）
TIM_ICInitStructure.TIM_Channel     = TIM_Channel_1;
TIM_ICInitStructure.TIM_ICPolarity  = TIM_ICPolarity_Rising;
TIM_ICInitStructure.TIM_ICSelection = TIM_ICSelection_DirectTI;
TIM_ICInit(TIM3, &TIM_ICInitStructure);

TIM_ICInitStructure.TIM_Channel     = TIM_Channel_2;
TIM_ICInitStructure.TIM_ICPolarity  = TIM_ICPolarity_Falling;
TIM_ICInitStructure.TIM_ICSelection = TIM_ICSelection_IndirectTI;
TIM_ICInit(TIM3, &TIM_ICInitStructure);

// 或直接用 PWM 输入模式（等价于上面两步）
TIM_PWMIConfig(TIM3, &TIM_ICInitStructure);
```

## 六、编码器接口

```c
void Encoder_Init(void)
{
    GPIO_InitTypeDef        GPIO_InitStructure;
    TIM_TimeBaseInitTypeDef TIM_TimeBaseInitStructure;
    TIM_ICInitTypeDef       TIM_ICInitStructure;

    RCC_APB1PeriphClockCmd(RCC_APB1Periph_TIM3, ENABLE);
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOA, ENABLE);

    // PA6 → TIM3_CH1, PA7 → TIM3_CH2，上拉输入
    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_IPU;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_6 | GPIO_Pin_7;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOA, &GPIO_InitStructure);

    TIM_TimeBaseInitStructure.TIM_ClockDivision     = TIM_CKD_DIV1;
    TIM_TimeBaseInitStructure.TIM_CounterMode       = TIM_CounterMode_Up;
    TIM_TimeBaseInitStructure.TIM_Period            = 65536 - 1;
    TIM_TimeBaseInitStructure.TIM_Prescaler         = 1 - 1;
    TIM_TimeBaseInitStructure.TIM_RepetitionCounter = 0;
    TIM_TimeBaseInit(TIM3, &TIM_TimeBaseInitStructure);

    // 编码器接口配置：TI1 和 TI2 都触发，4 倍频
    TIM_ICInitStructure.TIM_Channel     = TIM_Channel_1;
    TIM_ICInitStructure.TIM_ICFilter    = 0x0F;
    TIM_ICInitStructure.TIM_ICPolarity  = TIM_ICPolarity_Rising;
    TIM_ICInitStructure.TIM_ICPrescaler = TIM_ICPSC_DIV1;
    TIM_ICInitStructure.TIM_ICSelection = TIM_ICSelection_DirectTI;
    TIM_ICInit(TIM3, &TIM_ICInitStructure);

    TIM_ICInitStructure.TIM_Channel     = TIM_Channel_2;
    TIM_ICInit(TIM3, &TIM_ICInitStructure);

    // 编码器模式：TI1+TI2 都计数（4 倍频）
    TIM_EncoderInterfaceConfig(TIM3, TIM_EncoderMode_TI12,
                               TIM_ICPolarity_Rising, TIM_ICPolarity_Rising);

    TIM_Cmd(TIM3, ENABLE);
}

int16_t Encoder_Get(void)
{
    int16_t Temp = TIM_GetCounter(TIM3);
    TIM_SetCounter(TIM3, 0);   // 读完清零
    return Temp;
}
```

## 七、常见问题

| 现象 | 原因 | 解决 |
|---|---|---|
| PWM 没输出 | 引脚没配复用推挽 | `GPIO_Mode_AF_PP` |
| PWM 没输出（TIM1） | 没调 `TIM_CtrlPWMOutputs` | 加 `TIM_CtrlPWMOutputs(TIM1, ENABLE)` |
| 频率不对 | PSC/ARR 算错，或 APB1 定时器时钟忘了 ×2 | 用 `RCC_GetClocksFreq` 确认 |
| 定时器一开就进中断 | 没清更新标志 | `TIM_ClearFlag(TIMx, TIM_FLAG_Update)` |
| 中断进不去 | NVIC 没配 / 函数名错 | 检查 `TIMx_IRQHandler` 拼写 |
| 输入捕获测不准 | 没有清零计数器 | 第一次捕获后 `TIM_SetCounter(TIMx, 0)` |
| 舵机抖动 | PWM 频率不是 50Hz，或电源不稳 | 确认 ARR/PSC，单独供电 |
| 编码器计数反向 | A/B 相接反 | 交换 A/B 相，或改 `TIM_ICPolarity` |
| TIM4 无输出 | TIM4 只有 4 个通道但没有互补/死区 | 正常，TIM4 是通用定时器 |

### 7.1 TIM 通道与引脚对应（无重映射）

| 定时器 | CH1 | CH2 | CH3 | CH4 |
|---|---|---|---|---|
| TIM1 | PA8 | PA9 | PA10 | PA11 |
| TIM2 | PA0 | PA1 | PA2 | PA3 |
| TIM3 | PA6 | PA7 | PB0 | PB1 |
| TIM4 | PB6 | PB7 | PB8 | PB9 |

> 重映射后引脚会变，见 AFIO 章节。
