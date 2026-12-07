# HiAgent 嵌入式辅助开发助手

在 **HiAgent（火山引擎私有化部署）** 平台上从零搭建并发布的一个面向单片机 / 嵌入式固件开发的 AI 助手，具备**提示词、知识库、联网插件、代码审查工作流**四项能力。

本仓库是这次搭建的**可复用产物**：提示词全文、知识库源文档、GUI 自动化工具脚本，以及完整的搭建实录与踩坑记录。不包含任何平台地址、APPID、API Key 等私有信息。

---

## 它是什么

一个 Chatbot 型智能体，专门回答嵌入式开发问题：

| 能力 | 内容 |
|---|---|
| 系统提示词 | 五段式角色设定，覆盖 7 大技能域（MCU 平台 / 外设驱动 / RTOS / 通信协议 / 工具链 / 调试稳定性 / 代码质量） |
| 知识库 | STM32F103C8T6 + 江协科技教程体系，4 篇结构化文档 / 99 chunks / 向量检索 |
| 联网插件 | Bing Search（搜索 + 网页抓取），用于查 errata、数据手册、社区踩坑 |
| 工作流 | Start → 知识库检索 → LLM → End，代码静态检查 + 故障根因排序 |

回答风格：结论先行 → 原因分析 → 可编译代码 → 现场验证手段 → 风险提示。

---

## 目录结构

```
├── prompts/
│   ├── assistant-system-prompt.md        助手系统提示词（1749 字符）
│   └── workflow-llm-system-prompt.txt    工作流 LLM 节点提示词（429 字符）
├── knowledge-base/
│   ├── 01_芯片概览与时钟.md              芯片参数、48 脚定义、时钟树、外设基地址
│   ├── 02_GPIO与外部中断.md              GPIO 8 种模式、AFIO 重映射、EXTI 模板、NVIC 分组
│   ├── 03_定时器与PWM.md                 TIM 资源、定时公式、PWM/输入捕获/编码器
│   └── 04_ADC_DMA_USART.md               ADC 校准、DMA 通道映射、串口模板、DMA+空闲中断
├── docs/
│   ├── 搭建实录.md                       从建应用 → 配提示词 → 建知识库 → 挂插件 → 搭工作流 → 发布的全过程
│   └── 踩坑记录.md                       平台侧 4 个坑 + 本机 GUI 自动化 7 个坑
└── tools/                                Windows GUI 自动化脚本（UIA + SendInput）
    ├── di.ps1                            SendInput 点击/拖拽/截图（含 DPI 感知）
    ├── gui.ps1                           点击、输入、按键、截图基础封装
    ├── hi.ps1                            Chrome UIA 封装（动态 PID、控件枚举、按名点击）
    └── scroll.ps1                        滚轮控制（含 DPI 感知）
```

---

## 快速复用

1. **提示词**：把 `prompts/assistant-system-prompt.md` 全文粘进 HiAgent 应用的 Prompt 编辑器。
2. **知识库**：新建知识库 → Import file → 选 Markdown → 上传 `knowledge-base/` 下 4 个 md → 等待解析（约 1 分钟，切成 99 chunks）→ 挂到应用。
3. **插件**：插件市场搜 Bing Search → 添加 `bing_search` 和 `fetch_webpage` 两个工具。
4. **工作流**：新建工作流，按 `docs/搭建实录.md` 第五节连四个节点，LLM 节点提示词用 `prompts/workflow-llm-system-prompt.txt`。
5. **模型**：选 `Qwen` 系列（原因见踩坑记录第 1 条）。
6. **发布**：Publish and integration → 填版本号 → 发布。

> 建议直接换芯片平台使用：改 `knowledge-base/` 里的文档内容，提示词第 3 节「技能范围」相应调整即可，其余结构通用。

---

## 验证结果

| 测试 | 耗时 / Tokens | 结论 |
|---|---|---|
| TIM3_CH1 PWM 呼吸灯 1kHz 配置 | 76.0s / 10992 | 给出 PSC=71、ARR=999 推导 + 寄存器现场核对清单 + AFIO 重映射坑 |
| USART1 只发不收的代码审查 | 112.7s / 18748 | 表格列出 6 个问题 + 寄存器核对表 + 3 种验证手段 |
| 完整串口初始化代码审查（触发工作流） | 242.3s / 37675 | 工作流确认被自动调用，输出五段式 + 问题严重度表格 |

知识库命中测试：查询「TIM2 输出 PWM 呼吸灯，PSC 和 ARR 怎么配」→ 命中 3 chunk，score **0.848 / 0.847 / 0.835**，全部来自 `03_定时器与PWM.md`。

---

## 说明

- 知识库文档内容基于 **RM0008 参考手册公开信息** 与 **B 站江协科技《STM32 入门教程》** 的知识体系整理，代码范式为标准外设库（SPL）风格。
- `tools/` 下脚本是这次搭建过程中用来驱动 Windows Chrome 的自动化工具，与 HiAgent 本身无关，但对「用脚本操作没有开放 API 的 Web 控制台」这类任务可复用。
- 平台侧限制（API 网关未注册路由、模型适配器返回空、120 秒硬超时）见 `docs/踩坑记录.md`。

## License

MIT
