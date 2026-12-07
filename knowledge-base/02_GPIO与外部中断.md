# STM32F103C8T6 GPIO、EXTI 外部中断与 NVIC 标准库编程范式

> 本文给出江协科技教程中 GPIO 输出/输入、外部中断、AFIO 重映射的标准库完整代码范式与常见坑。

## 一、GPIO 基础

### 1.1 八种工作模式

| 模式 | 标准库枚举 | 用途 |
|---|---|---|
| 模拟输入 | `GPIO_Mode_AIN` | ADC 采集，关闭施密特触发器 |
| 浮空输入 | `GPIO_Mode_IN_FLOATING` | 外部已有上下拉（如串口 RX） |
| 上拉输入 | `GPIO_Mode_IPU` | 按键按下接地 |
| 下拉输入 | `GPIO_Mode_IPD` | 按键按下接 VCC |
| 开漏输出 | `GPIO_Mode_Out_OD` | I2C SDA/SCL，需外部上拉 |
| 推挽输出 | `GPIO_Mode_Out_PP` | LED、蜂鸣器、普通输出 |
| 复用开漏 | `GPIO_Mode_AF_OD` | 硬件 I2C、复用功能的开漏 |
| 复用推挽 | `GPIO_Mode_AF_PP` | USART TX、SPI SCK/MOSI、TIM PWM |

### 1.2 GPIO 输出初始化模板

```c
#include "stm32f10x.h"

void LED_Init(void)
{
    GPIO_InitTypeDef GPIO_InitStructure;

    // 1. 开启 GPIOA 时钟（APB2）
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOA, ENABLE);

    // 2. 配置 PA0 为推挽输出，50MHz
    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_Out_PP;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_0;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOA, &GPIO_InitStructure);

    // 3. 默认输出高电平（LED 熄灭，低电平点亮）
    GPIO_SetBits(GPIOA, GPIO_Pin_0);
}

void LED_TurnOn(void)  { GPIO_ResetBits(GPIOA, GPIO_Pin_0); }  // 低电平点亮
void LED_TurnOff(void) { GPIO_SetBits(GPIOA, GPIO_Pin_0); }
void LED_Toggle(void)  { GPIO_WriteBit(GPIOA, GPIO_Pin_0,
                          (BitAction)(1 - GPIO_ReadOutputDataBit(GPIOA, GPIO_Pin_0))); }
```

> ⚠️ **必须在初始化前开时钟**。忘了 `RCC_APB2PeriphClockCmd` 是最常见的"代码没错但不工作"原因。

### 1.3 GPIO 输入初始化模板

```c
void Key_Init(void)
{
    GPIO_InitTypeDef GPIO_InitStructure;

    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOB, ENABLE);

    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_IPU;   // 上拉输入
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_1 | GPIO_Pin_11;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOB, &GPIO_InitStructure);
}

uint8_t Key_GetNum(void)
{
    uint8_t KeyNum = 0;
    if (GPIO_ReadInputDataBit(GPIOB, GPIO_Pin_1) == 0) {
        Delay_ms(20);                                          // 消抖
        while (GPIO_ReadInputDataBit(GPIOB, GPIO_Pin_1) == 0); // 等待松手
        Delay_ms(20);
        KeyNum = 1;
    }
    return KeyNum;
}
```

### 1.4 GPIO 常用 API

```c
// 写
GPIO_SetBits(GPIOx, GPIO_Pin_x);              // 置高
GPIO_ResetBits(GPIOx, GPIO_Pin_x);            // 置低
GPIO_WriteBit(GPIOx, GPIO_Pin_x, Bit_SET);    // 写单个位
GPIO_Write(GPIOx, 0x00FF);                    // 写整个端口（16 位）
// 读
uint8_t v = GPIO_ReadInputDataBit(GPIOx, GPIO_Pin_x);   // 读输入
uint16_t all = GPIO_ReadInputData(GPIOx);               // 读整个输入端口
uint8_t o = GPIO_ReadOutputDataBit(GPIOx, GPIO_Pin_x);  // 读输出寄存器
```

### 1.5 推挽 vs 开漏

| | 推挽 Push-Pull | 开漏 Open-Drain |
|---|---|---|
| 高电平 | 主动输出 VDD | 高阻态（靠外部上拉） |
| 低电平 | 主动拉 GND | 主动拉 GND |
| 驱动能力 | 强（可拉可灌） | 只能灌，高电平弱 |
| 典型用途 | LED、PWM、SPI | I2C、多机共享总线、电平转换 |

> ⚠️ I2C 的 SCL/SDA **必须用开漏**（`GPIO_Mode_Out_OD` 或 `GPIO_Mode_AF_OD`），否则多设备会短路。

## 二、AFIO 与引脚重映射

### 2.1 AFIO 时钟必须开启

```c
RCC_APB2PeriphClockCmd(RCC_APB2Periph_AFIO, ENABLE);
```

用到以下功能时**必须**开 AFIO 时钟：
- 外部中断 EXTI（任何引脚）
- 引脚重映射（`GPIO_PinRemapConfig`）
- 关闭 JTAG 保留 SWD（`GPIO_PinRemapConfig(GPIO_Remap_SWJ_JTAGDisable, ENABLE)`）

### 2.2 常用重映射

```c
// 关闭 JTAG，保留 SWD（释放 PA15/PB3/PB4 作普通 IO）
GPIO_PinRemapConfig(GPIO_Remap_SWJ_JTAGDisable, ENABLE);

// 完全关闭 SWJ（释放 PA13/PA14/PA15/PB3/PB4）—— 慎用，关闭后无法再调试
GPIO_PinRemapConfig(GPIO_Remap_SWJ_Disable, ENABLE);

// USART1 重映射到 PB6(TX)/PB7(RX)
GPIO_PinRemapConfig(GPIO_Remap_USART1, ENABLE);

// TIM3 部分重映射到 PB4(CH1)/PB5(CH2)/PB0(CH3)/PB1(CH4)
GPIO_PinRemapConfig(GPIO_PartialRemap_TIM3, ENABLE);

// TIM3 完全重映射到 PC6~PC9
GPIO_PinRemapConfig(GPIO_FullRemap_TIM3, ENABLE);

// TIM2 部分重映射 CH1/CH2 → PA15/PB3，CH3/CH4 → PB10/PB11
GPIO_PinRemapConfig(GPIO_PartialRemap1_TIM2, ENABLE);
```

> ⚠️ 重映射后**引脚编号变了**，GPIO 初始化要用新引脚，否则不输出。

## 三、EXTI 外部中断

### 3.1 中断线与引脚对应关系

| EXTI 线 | 可用引脚（同编号任选其一） |
|---|---|
| EXTI0 | PA0 / PB0 / PC0 / PD0 |
| EXTI1 | PA1 / PB1 / PC1 / PD1 |
| ... | ... |
| EXTI15 | PA15 / PB15 / PC15 / PD15 |

> ⚠️ **同编号只能选一个端口**。PA0 和 PB0 不能同时做 EXTI0。这是硬件限制，不是软件问题。

### 3.2 EXTI 配置完整模板（PB14 下降沿触发）

```c
void CountSensor_Init(void)
{
    GPIO_InitTypeDef         GPIO_InitStructure;
    EXTI_InitTypeDef         EXTI_InitStructure;
    NVIC_InitTypeDef         NVIC_InitStructure;

    // 1. 开时钟：GPIOB + AFIO
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOB, ENABLE);
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_AFIO,  ENABLE);

    // 2. GPIO 配为上拉输入
    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_IPU;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_14;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOB, &GPIO_InitStructure);

    // 3. AFIO 把 EXTI14 映射到 GPIOB
    GPIO_EXTILineConfig(GPIO_PortSourceGPIOB, GPIO_PinSource14);

    // 4. EXTI 线配置
    EXTI_InitStructure.EXTI_Line    = EXTI_Line14;
    EXTI_InitStructure.EXTI_Mode    = EXTI_Mode_Interrupt;      // 中断（非事件）
    EXTI_InitStructure.EXTI_Trigger = EXTI_Trigger_Falling;     // 下降沿
    EXTI_InitStructure.EXTI_LineCmd = ENABLE;
    EXTI_Init(&EXTI_InitStructure);

    // 5. NVIC 配置
    NVIC_InitStructure.NVIC_IRQChannel                   = EXTI15_10_IRQn;
    NVIC_InitStructure.NVIC_IRQChannelPreemptionPriority = 1;
    NVIC_InitStructure.NVIC_IRQChannelSubPriority        = 1;
    NVIC_InitStructure.NVIC_IRQChannelCmd                = ENABLE;
    NVIC_Init(&NVIC_InitStructure);
}

// 6. 中断服务函数（必须写在 stm32f10x_it.c 或 main.c，函数名固定）
void EXTI15_10_IRQHandler(void)
{
    if (EXTI_GetITStatus(EXTI_Line14) == SET) {
        // 业务逻辑
        CountSensor_Count++;

        // 必须清除标志位，否则会一直进中断
        EXTI_ClearITPendingBit(EXTI_Line14);
    }
}
```

### 3.3 中断服务函数名对照表

| 中断线 | IRQn | 函数名 |
|---|---|---|
| EXTI0 | EXTI0_IRQn | `EXTI0_IRQHandler` |
| EXTI1 | EXTI1_IRQn | `EXTI1_IRQHandler` |
| EXTI2 | EXTI2_IRQn | `EXTI2_IRQHandler` |
| EXTI3 | EXTI3_IRQn | `EXTI3_IRQHandler` |
| EXTI4 | EXTI4_IRQn | `EXTI4_IRQHandler` |
| EXTI5~9 | EXTI9_5_IRQn | `EXTI9_5_IRQHandler` |
| EXTI10~15 | EXTI15_10_IRQn | `EXTI15_10_IRQHandler` |

> ⚠️ EXTI5~9 **共用一个**中断服务函数，EXTI10~15 也共用一个。函数里必须判断具体是哪条线。

### 3.4 NVIC 优先级分组

```c
// 在 main 开头设置一次，全工程只用一种分组
NVIC_PriorityGroupConfig(NVIC_PriorityGroup_2);
// Group_2: 2 位抢占优先级(0~3) + 2 位响应优先级(0~3)
```

| 分组 | 抢占位 | 响应位 | 抢占级数 | 响应级数 |
|---|---|---|---|---|
| Group_0 | 0 | 4 | 0（无抢占） | 0~15 |
| Group_1 | 1 | 3 | 0~1 | 0~7 |
| Group_2 | 2 | 2 | 0~3 | 0~3 |
| Group_3 | 3 | 1 | 0~7 | 0~1 |
| Group_4 | 4 | 0 | 0~15 | 0（无响应） |

- **抢占优先级**：数值小的高，可打断正在执行的低抢占级中断（嵌套）
- **响应优先级**：抢占级相同时，同时挂起则数值小的先执行，但**不能嵌套**

> ⚠️ `NVIC_PriorityGroupConfig` 只能调用一次，多次调用行为未定义。

## 四、常见问题排查

### 4.1 中断不进

按顺序检查：
1. `RCC_APB2PeriphClockCmd(RCC_APB2Periph_AFIO, ENABLE)` 有没有调？
2. `GPIO_EXTILineConfig()` 有没有调？端口/引脚号对不对？
3. `EXTI_InitStructure.EXTI_Mode` 是不是 `EXTI_Mode_Interrupt`（不是 Event）？
4. NVIC 的 `NVIC_IRQChannelCmd` 是不是 `ENABLE`？
5. 中断服务函数名是否**完全一致**（大小写、拼写）？拼错不会报错，只是不执行
6. 触发边沿是否匹配实际信号？

### 4.2 中断一直进（死循环）

- 忘了 `EXTI_ClearITPendingBit()`，或清错了线
- 电平持续满足触发条件（比如低电平触发但信号一直低）

### 4.3 中断进一次就不进了

- 标志位没清
- 在中断里做了阻塞操作（`Delay_ms`），导致后续中断丢失
- 中断服务函数里调用了 `printf`（重定向到串口，慢且可能阻塞）

> ⚠️ **中断服务函数要短**。只做标志位设置、数据搬运，业务逻辑放主循环。

### 4.4 按键抖动导致多次触发

硬件：按键两端并 100nF 电容
软件：EXTI 触发后延时 20ms 再读电平确认，或改用定时器轮询消抖

```c
void EXTI15_10_IRQHandler(void)
{
    if (EXTI_GetITStatus(EXTI_Line14) == SET) {
        Delay_ms(20);   // ⚠️ 不推荐在中断里延时，仅演示
        if (GPIO_ReadInputDataBit(GPIOB, GPIO_Pin_14) == 0) {
            CountSensor_Count++;
        }
        EXTI_ClearITPendingBit(EXTI_Line14);
    }
}
```
