# STM32F103C8T6 ADC、DMA、USART 串口通信标准库编程范式

> 覆盖 ADC 单/多通道采集、DMA 转运、USART 收发与 printf 重定向、串口收发不定长数据。

## 一、ADC 模数转换

### 1.1 资源

- 2 个 12 位逐次逼近 ADC（ADC1/ADC2）
- 转换时间 1 μs（ADCCLK = 14MHz 时；标准配置 ADCCLK = 12MHz，转换时间 1.17μs）
- 最多 16 个外部通道 + 2 个内部通道（温度传感器、Vrefint）
- 转换范围 0 ~ 3.6V（**实际不能超过 VDDA = 3.3V**）

### 1.2 通道与引脚对应

| 通道 | 引脚 | 通道 | 引脚 |
|---|---|---|---|
| ADC12_IN0 | PA0 | ADC12_IN8 | PB0 |
| ADC12_IN1 | PA1 | ADC12_IN9 | PB1 |
| ADC12_IN2 | PA2 | ADC12_IN10 | PC0 |
| ADC12_IN3 | PA3 | ADC12_IN11 | PC1 |
| ADC12_IN4 | PA4 | ADC12_IN12 | PC2 |
| ADC12_IN5 | PA5 | ADC12_IN13 | PC3 |
| ADC12_IN6 | PA6 | ADC12_IN14 | PC4 |
| ADC12_IN7 | PA7 | ADC12_IN15 | PC5 |
| 内部温度 | ADC_Channel_16 | Vrefint | ADC_Channel_17 |

### 1.3 ADCCLK 分频

ADCCLK 最大 14MHz，PCLK2 = 72MHz，所以分频系数只能选 6（72/6 = 12MHz）。

```c
RCC_ADCCLKConfig(RCC_PCLK2_Div6);   // ADCCLK = 12MHz
```

### 1.4 单通道单次转换（江协 AD 单通道）

```c
void AD_Init(void)
{
    GPIO_InitTypeDef        GPIO_InitStructure;
    ADC_InitTypeDef         ADC_InitStructure;

    RCC_APB2PeriphClockCmd(RCC_APB2Periph_ADC1, ENABLE);
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOA, ENABLE);
    RCC_ADCCLKConfig(RCC_PCLK2_Div6);            // 12MHz

    // PA0 模拟输入
    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_AIN;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_0;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOA, &GPIO_InitStructure);

    ADC_InitStructure.ADC_ContinuousConvMode = DISABLE;        // 单次
    ADC_InitStructure.ADC_DataAlign          = ADC_DataAlign_Right;
    ADC_InitStructure.ADC_ExternalTrigConv   = ADC_ExternalTrigConv_None;
    ADC_InitStructure.ADC_Mode               = ADC_Mode_Independent;
    ADC_InitStructure.ADC_NbrOfChannel       = 1;
    ADC_InitStructure.ADC_ScanConvMode       = DISABLE;        // 非扫描
    ADC_Init(ADC1, &ADC_InitStructure);

    ADC_Cmd(ADC1, ENABLE);

    // ADC 校准（必须，否则精度差）
    ADC_ResetCalibration(ADC1);
    while (ADC_GetResetCalibrationStatus(ADC1) == SET);
    ADC_StartCalibration(ADC1);
    while (ADC_GetCalibrationStatus(ADC1) == SET);
}

uint16_t AD_GetValue(void)
{
    ADC_RegularChannelConfig(ADC1, ADC_Channel_0, 1, ADC_SampleTime_55Cycles5);
    ADC_SoftwareStartConvCmd(ADC1, ENABLE);
    while (ADC_GetFlagStatus(ADC1, ADC_FLAG_EOC) == RESET);
    return ADC_GetConversionValue(ADC1);
}
```

### 1.5 多通道扫描 + DMA

```c
uint16_t AD_Value[4];

void AD_Init(void)
{
    // ... 时钟、GPIO（PA0~PA3 都配 AIN）...

    // DMA1 通道1 ← ADC1
    DMA_InitTypeDef DMA_InitStructure;
    RCC_AHBPeriphClockCmd(RCC_AHBPeriph_DMA1, ENABLE);

    DMA_InitStructure.DMA_BufferSize          = 4;
    DMA_InitStructure.DMA_DIR                 = DMA_DIR_PeripheralSRC;
    DMA_InitStructure.DMA_M2M                 = DMA_M2M_Disable;
    DMA_InitStructure.DMA_MemoryBaseAddr      = (uint32_t)AD_Value;
    DMA_InitStructure.DMA_MemoryDataSize      = DMA_MemoryDataSize_HalfWord;
    DMA_InitStructure.DMA_MemoryInc           = DMA_MemoryInc_Enable;
    DMA_InitStructure.DMA_Mode                = DMA_Mode_Circular;
    DMA_InitStructure.DMA_PeripheralBaseAddr  = (uint32_t)&ADC1->DR;
    DMA_InitStructure.DMA_PeripheralDataSize  = DMA_PeripheralDataSize_HalfWord;
    DMA_InitStructure.DMA_PeripheralInc       = DMA_PeripheralInc_Disable;
    DMA_InitStructure.DMA_Priority            = DMA_Priority_Medium;
    DMA_Init(DMA1_Channel1, &DMA_InitStructure);
    DMA_Cmd(DMA1_Channel1, ENABLE);

    // ADC 连续 + 扫描
    ADC_InitStructure.ADC_ContinuousConvMode = ENABLE;
    ADC_InitStructure.ADC_ScanConvMode       = ENABLE;
    ADC_InitStructure.ADC_NbrOfChannel       = 4;
    ADC_Init(ADC1, &ADC_InitStructure);

    ADC_RegularChannelConfig(ADC1, ADC_Channel_0, 1, ADC_SampleTime_55Cycles5);
    ADC_RegularChannelConfig(ADC1, ADC_Channel_1, 2, ADC_SampleTime_55Cycles5);
    ADC_RegularChannelConfig(ADC1, ADC_Channel_2, 3, ADC_SampleTime_55Cycles5);
    ADC_RegularChannelConfig(ADC1, ADC_Channel_3, 4, ADC_SampleTime_55Cycles5);

    ADC_DMACmd(ADC1, ENABLE);
    ADC_Cmd(ADC1, ENABLE);
    // ... 校准 ...
    ADC_SoftwareStartConvCmd(ADC1, ENABLE);   // 启动后一直连续转换
}
```

> ⚠️ **必须 `ADC_Cmd` 之后再校准**，顺序反了校准无效。

## 二、DMA 直接存储器访问

### 2.1 DMA1 通道与外设对应

| 通道 | 外设请求 |
|---|---|
| DMA1_Channel1 | ADC1 / TIM2_CH3 / TIM4_CH1 |
| DMA1_Channel2 | SPI1_RX / USART3_TX / TIM1_CH1 / TIM2_UP / TIM3_CH3 |
| DMA1_Channel3 | SPI1_TX / USART3_RX / TIM1_CH2 / TIM3_CH4 / TIM3_UP |
| DMA1_Channel4 | SPI2_RX / USART1_TX / I2C2_TX / TIM1_CH4 / TIM1_TRIG / TIM1_COM / TIM4_CH2 |
| DMA1_Channel5 | SPI2_TX / USART1_RX / I2C2_RX / TIM1_UP / TIM2_CH1 / TIM4_CH3 |
| DMA1_Channel6 | USART2_RX / I2C1_TX / TIM1_CH3 / TIM3_CH1 / TIM3_TRIG |
| DMA1_Channel7 | USART2_TX / I2C1_RX / TIM2_CH2 / TIM2_CH4 / TIM4_UP |

> ⚠️ 通道是**固定映射**的，不能随便选。USART1_TX 只能用 DMA1_Channel4，USART1_RX 只能用 DMA1_Channel5。

### 2.2 内存到内存搬运模板

```c
void MyDMA_Init(uint32_t AddrA, uint32_t AddrB, uint16_t Size)
{
    DMA_InitTypeDef DMA_InitStructure;

    RCC_AHBPeriphClockCmd(RCC_AHBPeriph_DMA1, ENABLE);

    DMA_InitStructure.DMA_BufferSize          = Size;
    DMA_InitStructure.DMA_DIR                 = DMA_DIR_PeripheralSRC;
    DMA_InitStructure.DMA_M2M                 = DMA_M2M_Enable;      // 内存到内存
    DMA_InitStructure.DMA_MemoryBaseAddr      = AddrB;
    DMA_InitStructure.DMA_MemoryDataSize      = DMA_MemoryDataSize_Byte;
    DMA_InitStructure.DMA_MemoryInc           = DMA_MemoryInc_Enable;
    DMA_InitStructure.DMA_Mode                = DMA_Mode_Normal;
    DMA_InitStructure.DMA_PeripheralBaseAddr  = AddrA;
    DMA_InitStructure.DMA_PeripheralDataSize  = DMA_PeripheralDataSize_Byte;
    DMA_InitStructure.DMA_PeripheralInc       = DMA_PeripheralInc_Enable;
    DMA_InitStructure.DMA_Priority            = DMA_Priority_Medium;
    DMA_Init(DMA1_Channel1, &DMA_InitStructure);

    DMA_Cmd(DMA1_Channel1, ENABLE);
}
```

> ⚠️ 内存到内存模式只支持 **DMA1**，且不能用循环模式。

## 三、USART 串口

### 3.1 引脚对应

| USART | TX | RX | 总线 |
|---|---|---|---|
| USART1 | PA9 | PA10 | APB2（72MHz） |
| USART2 | PA2 | PA3 | APB1（36MHz） |
| USART3 | PB10 | PB11 | APB1（36MHz） |

重映射：
- USART1 → PB6/PB7
- USART2 → PD5/PD6（C8T6 无 PD，不可用）
- USART3 → PC10/PC11 或 PD8/PD9（C8T6 无 PD）

### 3.2 基本收发模板（USART1，115200）

```c
void Serial_Init(void)
{
    GPIO_InitTypeDef  GPIO_InitStructure;
    USART_InitTypeDef USART_InitStructure;

    RCC_APB2PeriphClockCmd(RCC_APB2Periph_USART1, ENABLE);
    RCC_APB2PeriphClockCmd(RCC_APB2Periph_GPIOA,  ENABLE);

    // PA9 TX 复用推挽
    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_AF_PP;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_9;
    GPIO_InitStructure.GPIO_Speed = GPIO_Speed_50MHz;
    GPIO_Init(GPIOA, &GPIO_InitStructure);

    // PA10 RX 上拉输入（或浮空输入）
    GPIO_InitStructure.GPIO_Mode  = GPIO_Mode_IPU;
    GPIO_InitStructure.GPIO_Pin   = GPIO_Pin_10;
    GPIO_Init(GPIOA, &GPIO_InitStructure);

    USART_InitStructure.USART_BaudRate            = 115200;
    USART_InitStructure.USART_HardwareFlowControl = USART_HardwareFlowControl_None;
    USART_InitStructure.USART_Mode                = USART_Mode_Tx | USART_Mode_Rx;
    USART_InitStructure.USART_Parity              = USART_Parity_No;
    USART_InitStructure.USART_StopBits            = USART_StopBits_1;
    USART_InitStructure.USART_WordLength          = USART_WordLength_8b;
    USART_Init(USART1, &USART_InitStructure);

    // 接收中断
    USART_ITConfig(USART1, USART_IT_RXNE, ENABLE);
    NVIC_InitTypeDef NVIC_InitStructure;
    NVIC_InitStructure.NVIC_IRQChannel                   = USART1_IRQn;
    NVIC_InitStructure.NVIC_IRQChannelPreemptionPriority = 1;
    NVIC_InitStructure.NVIC_IRQChannelSubPriority        = 1;
    NVIC_InitStructure.NVIC_IRQChannelCmd                = ENABLE;
    NVIC_Init(&NVIC_InitStructure);

    USART_Cmd(USART1, ENABLE);
}

void Serial_SendByte(uint8_t Byte)
{
    USART_SendData(USART1, Byte);
    while (USART_GetFlagStatus(USART1, USART_FLAG_TXE) == RESET);
}

void Serial_SendArray(uint8_t *Array, uint16_t Length)
{
    for (uint16_t i = 0; i < Length; i++) Serial_SendByte(Array[i]);
}

void Serial_SendString(char *String)
{
    while (*String) Serial_SendByte(*String++);
}
```

### 3.3 printf 重定向

```c
#include <stdio.h>

// 方法一：重定向 fputc（Keil MDK 用这个）
int fputc(int ch, FILE *f)
{
    Serial_SendByte((uint8_t)ch);
    return ch;
}

// 方法二：重定向 _write（GCC / ARM GCC 用这个）
int _write(int fd, char *pBuffer, int size)
{
    for (int i = 0; i < size; i++) Serial_SendByte(pBuffer[i]);
    return size;
}
```

> ⚠️ Keil 里用 `fputc` 重定向后，如果程序卡死在 printf，通常是没勾 **Use MicroLIB**（Options → Target → 勾选 Use MicroLIB）。

### 3.4 串口接收中断 + 不定长数据

```c
uint8_t Serial_RxData;
uint8_t Serial_RxFlag;

void USART1_IRQHandler(void)
{
    if (USART_GetITStatus(USART1, USART_IT_RXNE) == SET) {
        Serial_RxData = USART_ReceiveData(USART1);
        Serial_RxFlag = 1;
        USART_ClearITPendingBit(USART1, USART_IT_RXNE);
    }
}

uint8_t Serial_GetRxFlag(void)
{
    if (Serial_RxFlag) { Serial_RxFlag = 0; return 1; }
    return 0;
}
```

### 3.5 串口 + DMA + 空闲中断接收不定长数据（进阶）

```c
uint8_t RxBuffer[256];
volatile uint16_t RxLen = 0;

void Serial_Init_DMA(void)
{
    // ... GPIO、USART 同上 ...

    // DMA1_Channel5 ← USART1_RX
    DMA_InitTypeDef DMA_InitStructure;
    RCC_AHBPeriphClockCmd(RCC_AHBPeriph_DMA1, ENABLE);
    DMA_InitStructure.DMA_BufferSize          = sizeof(RxBuffer);
    DMA_InitStructure.DMA_DIR                 = DMA_DIR_PeripheralSRC;
    DMA_InitStructure.DMA_M2M                 = DMA_M2M_Disable;
    DMA_InitStructure.DMA_MemoryBaseAddr      = (uint32_t)RxBuffer;
    DMA_InitStructure.DMA_MemoryDataSize      = DMA_MemoryDataSize_Byte;
    DMA_InitStructure.DMA_MemoryInc           = DMA_MemoryInc_Enable;
    DMA_InitStructure.DMA_Mode                = DMA_Mode_Normal;
    DMA_InitStructure.DMA_PeripheralBaseAddr  = (uint32_t)&USART1->DR;
    DMA_InitStructure.DMA_PeripheralDataSize  = DMA_PeripheralDataSize_Byte;
    DMA_InitStructure.DMA_PeripheralInc       = DMA_PeripheralInc_Disable;
    DMA_InitStructure.DMA_Priority            = DMA_Priority_Medium;
    DMA_Init(DMA1_Channel5, &DMA_InitStructure);
    DMA_Cmd(DMA1_Channel5, ENABLE);

    USART_DMACmd(USART1, USART_DMAReq_Rx, ENABLE);
    USART_ITConfig(USART1, USART_IT_IDLE, ENABLE);   // 空闲中断
    // ... NVIC ...
    USART_Cmd(USART1, ENABLE);
}

void USART1_IRQHandler(void)
{
    if (USART_GetITStatus(USART1, USART_IT_IDLE) == SET) {
        // 清除空闲标志：先读 SR 再读 DR
        volatile uint32_t tmp = USART1->SR;
        tmp = USART1->DR;

        RxLen = sizeof(RxBuffer) - DMA_GetCurrDataCounter(DMA1_Channel5);

        // 处理 RxBuffer[0..RxLen-1]

        // 重启 DMA
        DMA_Cmd(DMA1_Channel5, DISABLE);
        DMA_SetCurrDataCounter(DMA1_Channel5, sizeof(RxBuffer));
        DMA_Cmd(DMA1_Channel5, ENABLE);
    }
}
```

> ⚠️ **空闲中断标志清除顺序**：必须先读 `SR` 再读 `DR`，否则清不掉。

## 四、常见问题

| 现象 | 原因 | 解决 |
|---|---|---|
| 串口收到乱码 | 波特率不匹配 | 两边都设 115200，确认 PCLK 配置 |
| 串口完全无输出 | TX 引脚没配复用推挽 | `GPIO_Mode_AF_PP` |
| 串口能发不能收 | RX 引脚模式错 | 用 `GPIO_Mode_IPU` 或 `GPIO_Mode_IN_FLOATING` |
| printf 卡死 | Keil 没勾 Use MicroLIB | Options → Target → Use MicroLIB |
| printf 无输出但程序不卡 | fputc 没重定向 | 加 `int fputc(int ch, FILE *f)` |
| ADC 值跳变严重 | 没校准 / 采样时间太短 / 参考电压不稳 | 加校准、改 `ADC_SampleTime_55Cycles5`、VDDA 加 100nF+10μF |
| ADC 值一直是 0 或 4095 | 引脚模式不是 AIN / 通道号错 | `GPIO_Mode_AIN`，核对 `ADC_Channel_x` |
| DMA 不转运 | 通道选错 / 时钟没开 / 外设没 `DMA_Cmd` | 查通道映射表，加 `USART_DMACmd`/`ADC_DMACmd` |
| DMA 传一半就停 | 用了 Normal 模式 | 改 `DMA_Mode_Circular` 或手动重启 |
| 中断里 printf 卡死 | printf 阻塞等 TXE，中断优先级冲突 | 中断里只置标志，主循环打印 |
