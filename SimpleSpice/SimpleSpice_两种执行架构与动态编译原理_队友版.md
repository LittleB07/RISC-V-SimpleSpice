# SimpleSpice 执行架构深度解析：固定固件传参 vs 实时编译动态灌入 IMEM

> 写给队友的技术分享文档。本文先拆解我们当前已经跑通的 **“固定机器码 + 串口传参”** 架构，再重点展开更具教学和工程价值的升级方案——**“HTML 输入 → 现场生成 C → 编译成汇编 → 转机器码 → UART 动态写入 FPGA 指令内存并执行”**，方便大家吃透原理、评估取舍，并按需一起动手升级。

---

## 一、现状拆解：目前版本是怎么工作的？（固定机器码 + 只传数据）

目前 `SimpleSpice` 已经跑通了 Basys3 真机 UART 通信（100 MHz 时序收敛 WNS = `+0.327 ns`），它采用的是**传统嵌入式/单片机（MCU）的经典模式**——**程序写死在芯片里，每次只通过串口发数据**：

```mermaid
flowchart LR
    A["离线提前编译<br/>simple_spice.c → 302条机器码"] -.综合写死在位流里.-> IMEM["FPGA imem<br/>(只读 ROM)"]
    UI["网页 HTML (app.js)<br/>填电阻/拓扑"] -->|JSON| PY["Python 后端 (engine.py)<br/>不调 GCC, 打包成 56B binary32"]
    PY -->|UART 115200 bps<br/>60B 请求帧| BRIDGE["top_uart_spice.v<br/>按住 cpu_reset=1"]
    BRIDGE -->|写入参数| DMEM["FPGA dmem<br/>0x100..0x134"]
    BRIDGE -->|释放 cpu_reset=0| CPU["自研 RISC-V CPU<br/>跑 imem 里固定程序"]
    IMEM --> CPU
    DMEM <--> CPU
    CPU -->|写结果 + 0x600D| BRIDGE
    BRIDGE -->|UART 88B 响应帧<br/>cycles + 结果 + 签名| PY
    PY --> UI
```

具体分成 4 步：
1. **提前离线编译好**：`software/simple_spice.c` 已经提前用 `riscv-none-elf-gcc` 编译成了固定的 302 条指令（`simple_spice_riscvtest.txt`，1208 字节），在 Vivado 综合生成 `top_uart_spice.bit` 时，**直接初始化写死在 FPGA 的指令存储器 `imem` 里**。
2. **HTML 收集参数**：你在网页改完电阻、电源、拓扑点“运行”，`app.js` 把参数打包成 JSON 发给本地 Python 后端 `/api/run`。
3. **Python 只打包数据，不编译**：`engine.py` 不会启动 GCC，而是把 13 个参数直接转成 IEEE-754 binary32 十六进制，加上一个随机生成的 32 位 `nonce`（共 14 个字 = 56 字节）。
4. **UART 只写数据内存 `dmem`**：FPGA 收到请求帧后，按住 `cpu_reset = 1` 把 56 字节写进 `dmem[0x100..0x134]`，CRC-16 校验通过后再释放 `cpu_reset = 0` 让 CPU 去跑 `imem` 里早已固定的机器码；算完写回 `dmem[0x200..0x24C]` 和 `0x600D`，硬件桥接器再把 88 字节结果回传给网页。

---

## 二、理想升级流程：HTML → C → 汇编 → 机器码 → 动态灌入 IMEM

如果把流程升级为我们理想中的完整编译执行闭环，链路会变成这样：

```mermaid
flowchart LR
    UI["1. HTML 网页<br/>输入电阻与拓扑"] -->|JSON| GEN["2. 现场生成 C 源码<br/>将阻值与 nonce 写入常量"]
    GEN -->|gcc -S| ASM["3. 编译成 RISC-V 汇编<br/>simple_spice.s"]
    ASM -->|汇编+链接+audit| HEX["4. 生成 32 位机器码<br/>~300 字 + 白名单审计"]
    HEX -->|UART 115200 bps<br/>~1.2 KB 约 110 ms| BRIDGE["5. top_uart_spice.v<br/>按住 cpu_reset=1 写 imem"]
    BRIDGE -->|动态写入| IMEM["FPGA imem<br/>(可写指令 RAM)"]
    BRIDGE -->|CRC 通过, 释放复位| CPU["6. 自研 RISC-V CPU<br/>从 PC=0 现场执行新程序"]
    IMEM --> CPU
    CPU -->|7. 回传 88B 结果与周期数| UI
```

### 为什么这个升级方案非常值得做？
1. **把整门课的知识点彻底串成闭环**
   我们前面专门研究了“C 语言是如何一步步变成汇编和机器码的”，还手写了 FPU 和五级流水线 CPU。升级后，答辩演示时点一下按钮，现场就能一步步展开给老师看：**刚才填的电阻 → 现场生成的 C 代码 → GCC 编出来的 RISC-V 汇编 → 32 位十六进制机器码 → 通过串口灌进 FPGA 执行 → 板子数码管亮出结果**。
2. **彻底摆脱“改一行 C 代码就要重跑 Vivado 综合 5 分钟”的痛点**
   现在的架构里，`imem` 是综合写死的 ROM，哪怕只改了 C 程序里一个公式，也得重新跑一遍 Vivado 综合、布局布线、生成 bitstream 再烧录。一旦给 `imem` 加上 UART 写入能力，**FPGA 只需要烧录一次通用的“RISC-V + Bootloader”位流**，以后无论怎么改 C 程序（甚至以后想跑最短路径、矩阵乘法、滤波算法），100 毫秒串口一发就能直接在板子上跑！
3. **算一笔真实的时间账：全程不到 1 秒！**
   很多人担心“每次点按钮都重新编译再传整个程序，会不会很慢？”其实完全不会：
   - **GCC 现场编译 100 多行裸机 C**：约 `200 ~ 400 ms`
   - **串口下发 300 条指令（1200 字节 @ 115200 bps，每字节 10 bit）**：`1200 × 10 / 115200 ≈ 104 ms`
   - **FPGA 100 MHz CPU 真正计算（约 750 个时钟周期）**：`7.5 µs`（0.0075 毫秒）
   - **串口回传 88 字节结果**：约 `7.6 ms`
   - **总耗时**：大约 **0.4 ~ 0.6 秒**，交互依然非常丝滑！
4. **最硬核的“真机自证”**
   每次微调一个电阻值（比如把 $R_C$ 从 `2.2 kΩ` 改成 `2.3 kΩ`），现场生成的 C 源码、汇编、机器码和镜像 SHA-256 全部会实时变化，FPGA 执行的是刚刚通过串口灌进去的新机器码，完全不存在“预先写死答案”的可能。

---

## 三、两种架构全面对比（从计算机组成原理视角）

| 对比维度 | 现状：固定固件 + 传参模式 | 升级：实时编译 + 动态灌入 IMEM |
|---|---|---|
| **对应真实工程概念** | 嵌入式 MCU 固件（程序烧死在 Flash，串口收发数据包） | Bootloader / 在线程序加载器（串口下载机器码进指令 RAM 再跳转到 `PC=0`） |
| **网页点击后的动作** | 打包 56B 参数 → UART 写 `dmem` → 跑固定 `imem` | 生成 C → `gcc -S` 汇编 → 链接机器码 + 审计 → UART 写 `imem` → 从 `PC=0` 执行 |
| **真机单次耗时** | 约 `10 ms` | 约 `400 ~ 600 ms`（编译占大头，串口传 1.2 KB 仅 ~110 ms） |
| **硬件 `imem` 结构** | 只读 ROM（`$readmemh` 综合初始化） | 可写 RAM（组合读 + 同步写，综合为 Artix-7 Distributed RAM） |
| **修改 C 算法成本** | 必须重新运行 Vivado 综合布线 + 烧录位流（数分钟） | **无需重跑 Vivado**，直接发新机器码即可运行 |
| **CPU 核心改动量** | 0 行 | **依然 0 行**（只改外围 `imem` 和 `top_uart_spice.v`） |
| **答辩展示效果** | 强调“低延迟真机硬件加速” | 强调“C → 汇编 → 机器码 → FPGA 真机执行”完整计算机系统栈 |

---

## 四、具体怎么改造？只需要动这 3 块

如果团队决定动手把当前项目升级为动态灌入 `imem`，改动范围非常清晰且隔离良好，**完全不碰已 100 MHz 收敛的 `datapath.v`、`ALU.v`、`control_unit.v`、`hazard.v`、`fp_*.v`**：

### 改动 1：硬件端把只读 `mem_inst` 换成可写 `mem_inst_ram`
原工程的 `mem_inst.v` 是组合读的只读 ROM。我们在 `SimpleSpice/rtl/` 下新建一个带同步写口的 `mem_inst_ram.v`：

```verilog
module mem_inst_ram (
    input         clk,
    input         we,        // 仅在 cpu_reset == 1 时由 UART 桥接器拉高
    input  [9:0]  waddr,     // 0 ~ 1023 字地址
    input  [31:0] wdata,     // 刚收满的 32 位 RISC-V 指令字
    input  [31:0] addr,      // CPU 的 PC（字节地址）
    output [31:0] inst       // 输出给 CPU 取指级
);
    reg [31:0] RAM [0:1023];

    // 写口：同步写（只在 CPU 复位期间由 UART 灌入机器码）
    always @(posedge clk) begin
        if (we)
            RAM[waddr] <= wdata;
    end

    // 读口：保持与原 mem_inst.v 完全一致的组合读，不改变五级流水线取指拍数！
    assign inst = RAM[addr[11:2]];
endmodule
```

> **FPGA 底层小知识（队友必看）**：
> - 为什么这里读口用 `assign` 组合读而不是 `always @(posedge clk)` 同步读？因为我们的 CPU 取指级 `PC -> imem -> IF/ID 寄存器` 原本就是按**单周期组合读**设计的，如果改成同步读（BRAM）会多一拍延迟，导致分支跳转和流水线控制全都要重写。
> - Artix-7（Basys3）中，`1024 × 32 bit` 的“同步写 + 异步读”会被 Vivado 自动综合成 **Distributed RAM（LUTRAM）**，大约占用 `512` 个 LUT（Basys3 一共有 20,800 个 LUT，占比不到 2.5%），而且不需要担心 BRAM 延迟，100 MHz 时序极易收敛。

### 改动 2：升级 `top_uart_spice.v` 的串口协议（支持变长机器码帧）
原来 PC → FPGA 的请求帧固定是 14 个字（56 字节参数）；升级后只需要在帧头后面加一个 **2 字节的指令字数 `word_count`**，后面紧跟 `word_count` 条 32 位指令字：

| 字段 | 旧协议（传参写 `dmem`） | 新协议（灌机器码写 `imem`） |
|---|---|---|
| 帧头 | `0xAA 0x55`（2 B） | `0xAA 0x55`（2 B） |
| 长度 | 无（写死 14 字） | `word_count`（2 B 小端 `uint16`，限制 `1..1024`） |
| 负载 | `nonce` + 13 个参数字（56 B） | `code_words[0 .. word_count-1]`（`4 × word_count` B） |
| 校验 | CRC-16/CCITT-FALSE（2 B） | CRC-16/CCITT-FALSE（2 B，覆盖长度+全部指令） |
| 响应帧（FPGA → PC） | **不变**：88 B（`0x55 0xAA` + `cycles` + 20 输出字 + CRC-16） | **不变**：88 B（`0x55 0xAA` + `cycles` + 20 输出字 + CRC-16） |

硬件状态机几乎只是把原来的“写 `dmem` 14 次”改成“写 `mem_inst_ram` `word_count` 次”：
1. 收到 `word_count == 0` 或 `word_count > 1024` 时直接丢弃并点亮 `LED[3]`（错误灯）；
2. 收完所有指令并核对 CRC-16 无误后，拉低 `cpu_reset = 0` 让 CPU 从 `PC = 0` 开始跑新程序；
3. 保留原有的 `BTNC` 物理冻结按键、50,000 拍超时看门狗和 4 位数码管显示逻辑。

### 改动 3：C 程序参数内联 + Python 后端实时分步编译
1. **C 侧**：在 `simple_spice.c` 中通过宏（如 `#ifdef SPICE_INLINE_PARAMS`）直接包含后端刚刚生成的 `spice_params.h`：
   ```c
   // 后端根据网页表单现场生成的 spice_params.h 示例
   static const Inputs INLINE_INPUT = {
       .topology  = 0u,          // 共射 CE
       .bypass_ce = 1u,          // 射极旁路开启
       .Vcc       = 0x41400000u, // 12.0 V
       .Rb1       = 0x47379800u, // 47000 Ω
       // ... 其余电阻与偏置参数 ...
       .nonce     = 0x3F175255u  // 本次随机挑战值
   };
   ```
   这样编译出来的机器码里**直接嵌进了本次的电阻和 `nonce`**，甚至不需要往 `dmem[0x100]` 传输入数据。
2. **Python 后端分步编译并保存产物**：
   - **Step 1**：生成 `spice_params.h`；
   - **Step 2**：调用 `riscv-none-elf-gcc -S ...` 生成可读的 `simple_spice.s`（保留给网页展示）；
   - **Step 3**：将 `startup.S` + `simple_spice.s` 汇编链接成 `.elf` → `objcopy -O binary` 生成 `.bin` → 跑 `audit_spice.py` 确认全部指令属于 49 条合法指令且 ≤ 1024 字；
   - **Step 4**：把机器码通过 UART 灌入 Basys3（或在 XSim 模式下直接交给 `tb_simple_spice.sv` 加载）并等待 88 字节响应。
3. **网页前端展示**：
   - 主界面保持简洁不变；在底部折叠的“校验详情”里新增三个标签页：**`C 源码`** / **`RISC-V 汇编 (.s)`** / **`32 位机器码 (.hex)`**，并在状态条显示本次编译耗时和镜像 SHA-256，演示时点开即可一目了然。

---

## 五、团队讨论与分工建议

如果我们要在课程汇报前把这个升级做出来，可以这样并行分工（预计半天就能全部跑通）：

1. **硬件方向（RTL + 时序）**：
   - 编写 `rtl/mem_inst_ram.v`，修改 `rtl/top_uart_spice.v` 状态机支持变长指令帧写入 `imem`；
   - 更新 `sim/tb_uart_spice.sv`，用真实串口波形仿真“灌入 300 条指令 → 执行 → 回传”；
   - 运行 `scripts/build_uart_bitstream.tcl` 确认 100 MHz 时序收敛并重新生成 `top_uart_spice.bit`。
2. **软件与网页方向（编译链路 + 展示）**：
   - 在 `webapp/` 中封装实时调用 `riscv-none-elf-gcc` 的编译模块（带 `audit_spice.py` 白名单审计）；
   - 更新 `webapp/board_uart.py` 发送新变长指令帧；
   - 在网页底部折叠面板里接入 C / 汇编 / 机器码与 SHA-256 展示，并跑通 12 组电路回归验证。

> **思考题（答辩可能会被老师问到）**：
> 1. 如果把 `mem_inst_ram` 改成同步读（用 BRAM 而不是 LUTRAM），会对我们的五级流水线产生什么影响？需要怎么改 `PC` 和分支冲刷逻辑？
> 2. 串口波特率如果从 `115200 bps` 提高到 `921600 bps`，`BIT_TICKS` 应该设成多少？传输 1.2 KB 机器码的时间能压缩到多少毫秒？
