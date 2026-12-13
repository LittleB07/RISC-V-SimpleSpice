# SimpleSpice 系统原理与实现指南（队友学习版）

> 本文档面向团队成员，完整梳理 **SimpleSpice（基于自研 RISC-V CPU 的固定拓扑三极管放大器分析系统）** 的软硬件协同原理：从网页输入参数、C 语言调用精简浮点指令、Basys3 串口硬件桥接，到“如何证明计算确实在 FPGA 板卡的 RISC-V CPU 上完成”。

---

## 一、系统整体架构

系统由 **前端网页**、**Python 本地后端** 和 **RISC-V 硬件执行端**（支持 Vivado XSim RTL 仿真 与 Basys3 真机 UART 两种模式）组成：

```mermaid
flowchart LR
    UI["本地网页 (index.html / app.js / circuit.js)<br/>选择 CE/CB/CC 拓扑与阻值"] -->|HTTP POST /api/run| PY["Python 后端 (server.py / engine.py)<br/>参数打包为 IEEE-754 + 生成 nonce"]
    PY -->|模式1: XSim 仿真| SIM["tb_simple_spice.sv<br/>加载镜像 + 注入 dmem"]
    PY -->|模式2: Basys3 UART<br/>115200 bps, 60B 请求帧| FPGA["Basys3 FPGA (top_uart_spice.v)<br/>UART 桥接 DMA + 控制 cpu_reset"]
    FPGA -->|释放复位执行| CPU["自研 5 级流水线 RISC-V CPU<br/>RV32IM + 4 条 Zfinx 浮点指令"]
    CPU -->|写 dmem 输出区 + 0x600D| FPGA
    FPGA -->|88B 响应帧<br/>cycles + 输出区 + CRC16| PY
    PY -->|校验 CRC / 签名 + float64 参考对比| UI
```

核心设计原则：**不改动已经 100 MHz 时序收敛的 CPU 核心 RTL**（`datapath.v`、`ALU.v`、`control_unit.v`、`hazard.v`、`reg_file.v`、`fp_*.v`），所有板级串口通信、数码管显示和仿真驱动都在外围独立封装。

---

## 二、裸机 C 程序如何适配我们的精简 CPU？

### 1. 硬件指令集边界（49 条白名单）
我们的 CPU 支持：
- **45 条 RV32IM 整数指令**（含乘除取余）
- **4 条精简 Zfinx 单精度浮点指令**（`opcode = 7'b1010011`，直接复用通用整数寄存器 `x0~x31`，**没有独立 `f0~f31` 寄存器堆**）：
  - `FADD.S`（`funct7 = 0`）
  - `FSUB.S`（`funct7 = 4`）
  - `FMUL.S`（`funct7 = 8`）
  - `FDIV.S`（`funct7 = 12`）

硬件 **不支持** `FLW/FSW`、`FCVT.S.W`、`FCVT.W.S`、`FLT.S/FEQ.S`、`FSGNJ.S`、`FSQRT.S` 等其他浮点指令；指令存储器 `mem_inst` 和数据存储器 `mem_data` 各为 **4 KB（1024 个 32 位字）**。

### 2. 三个关键软件技巧（见 `software/fp_zfinx.h` 与 `software/simple_spice.c`）
1. **用 `uint32_t` 存浮点数 + 内联汇编发浮点指令**
   编译时使用 `-march=rv32im -mabi=ilp32 -Os -nostdlib`，禁止 GCC 偷偷生成未实现的浮点指令或拉入庞大的软浮点库，直接通过 `.insn` 发射 4 条硬件指令：
   ```c
   typedef uint32_t fp;
   __asm__(".insn r 0x53, 0, 0, %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); // FADD.S
   ```
   因为 Zfinx 复用 `x` 寄存器，存取浮点数直接走普通 `LW` / `SW`，零额外开销。
2. **用整数位操作替代缺失的浮点辅助指令**
   - **取负**：直接翻转最高位符号位 `x ^ 0x80000000u`。
   - **比大小**（判断截止区 $V_{th} \le V_{BE}$ 和饱和区 $V_{CE} \le 0.2\text{ V}$）：IEEE-754 正数按移码排列本身保序，负数按位取反后与正数统一映射到无符号单调键 `ordered(x)`，直接用 `BLTU/BGEU` 比较。
3. **二进制逐字白名单审计（`software/audit_spice.py`）**
   每次编译后，脚本逐条解码 `.bin` 中的每一个 32 位指令字，核对操作码、功能位和长度。当前实测镜像仅 **302 条指令（1208 字节）**，只用到白名单中的 19 种指令（含 41 条 `FADD.S`、7 条 `FSUB.S`、31 条 `FMUL.S`、44 条 `FDIV.S`），0 条非法指令。

---

## 三、电路分析模型与内存接口（ABI）

### 1. 支持的拓扑与计算步骤
`software/simple_spice.c` 支持分压偏置 NPN 晶体管的三种固定拓扑：**共射（CE=0）**、**共基（CB=1）**、**共集（CC=2）**：
1. **直流工作点（DC）**：先求戴维南等效 $V_{th}, R_{th}$；若 $V_{th} \le V_{BE}$ 判为 **截止（CUTOFF）**；否则计算 $I_B, I_C, I_E, V_B, V_E, V_C, V_{CE}$；若 $V_{CE} \le 0.2\text{ V}$ 判为 **饱和（SATURATION）** 并按 $V_{CE}=0.2\text{ V}$ 恒压降重算直流电流；其余为 **放大区（ACTIVE）**。
2. **中频小信号（AC，仅放大区有效）**：计算 $g_m = I_C/V_T$、$r_\pi = \beta/g_m$、$r_e = V_T/I_E$、$r_o = V_A/I_C$（$V_A=0$ 时 $r_o=\infty$），再根据拓扑和射极旁路开关 `bypass_ce` 求解电压增益 $A_v$、源增益 $A_{vs}$、输入电阻 $R_i$、输出电阻 $R_o$。

### 2. 数据内存（`dmem`）布局
所有浮点参数和结果都直接以 **32 位 IEEE-754 binary32（小端序）** 交互，CPU 无需做字符串解析：

| 字节地址 | 用途 | 内容 |
|---|---|---|
| `0x100 ~ 0x104` | 输入控制 | `topology` (0/1/2)、`bypass_ce` (0/1) |
| `0x108 ~ 0x130` | 输入参数（11 个 float32） | `Vcc, Rb1, Rb2, Rc, Re, Rl, Rs, beta, Vbe, Vt, Va`（SI 单位） |
| `0x134` | 防伪挑战值 | 主机随机生成的 32 位 `nonce` |
| `0x200` | 工作区状态 | `status`（`0=ACTIVE, 1=CUTOFF, 2=SATURATION`） |
| `0x204 ~ 0x244` | 输出结果（17 个 float32） | `Vth, Rth, Ib, Ic, Ie, Vb, Ve, Vc, Vce, gm, rpi, re, ro, Av, Avs, Ri, Ro` |
| `0x248` | 校验魔数 | 固定写入 `0x53504345` (`"SPCE"`) |
| `0x24C` | CPU 实时签名 | `signature = nonce ^ status ^ raw_Av ^ raw_Ri ^ raw_Ro ^ MAGIC` |
| `0x014` | 完成标志 | 全部计算写回完成后写入 `0x0000600D` |

---

## 四、Basys3 串口硬件桥接原理（`top_uart_spice.v`）

### 1. 为什么不用给 CPU 写串口中断和驱动？
给流水线 CPU 加外设总线和中断会改变关键路径时序。我们的方案采用 **“UART 桥接 DMA + `cpu_reset` 接管总线”**：

```verilog
// 当 cpu_reset == 1 时，UART 桥接器接管 dmem；当 cpu_reset == 0 时，交还给 RISC-V CPU
mem_data dmem(
    .clk(clk),
    .write_en (cpu_reset ? (state == STORE && !freeze) : cpu_store),
    .addr     (cpu_reset ? bridge_addr : cpu_addr),
    .writedata(cpu_reset ? buffer_word : cpu_wdata),
    .sdsrc    (cpu_reset ? 2'b10       : cpu_size),
    .readdata (rdata)
);
```

整个状态机工作流程非常干净：
1. **接收阶段（`cpu_reset = 1`）**：监听 Basys3 USB-UART（`RsRx = B18`，115200 bps 8N1），收到帧头 `0xAA 0x55` 后，依次把 14 个字（`nonce` + 13 个输入字）写入 `dmem[0x134]` 与 `dmem[0x100..0x130]`，同时硬件实时计算 CRC-16/CCITT-FALSE。
2. **执行阶段（`cpu_reset = 0`）**：CRC 校验通过后，拉低 `cpu_reset` 释放 CPU 从 `PC = 0` 开始执行，同时硬件计数器 `elapsed_cycles` 每拍加 1。
3. **回传阶段（`cpu_reset = 1`）**：监测到 CPU 向 `0x014` 写入 `0x600D` 时，立刻拉高 `cpu_reset` 停住 CPU、锁存 `elapsed_cycles`，再通过 `RsTx = A18` 发出 88 字节响应帧：
   - `0x55 0xAA`（2 B 帧头）+ `elapsed_cycles`（4 B）+ `dmem[0x200..0x24C]`（20 个字 = 80 B）+ `CRC-16`（2 B）。

> **实测时序结果**：`top_uart_spice` 在 Basys3（`xc7a35tcpg236-1`）100 MHz 时钟下布线后 **WNS = +0.327 ns、WHS = +0.018 ns**，完全收敛。

---

## 五、如何证明“确实是板子上的 CPU 算的，而不是网页假算”？

答辩或演示时，可以通过以下 **四重硬件级证据** 直接现场验证：

1. **动态 `nonce` 签名核验**：每次点击运行，网页随机生成 32 位 `nonce` 发给板子；RISC-V CPU 在 C 代码里把 `nonce` 与刚算出的 `status / Av / Ri / Ro` 异或生成 `signature` 回传。相同电路参数连点两次，`nonce` 和 `signature` 每次都变，杜绝“查表/缓存”。
2. **物理按键冻结反证（`BTNC`）**：板载中央按键 `BTNC` 直接连到硬件 `freeze`。现场按住 `BTNC` 再在网页点击运行，FPGA 拒绝响应，网页直接报串口超时；松开按键再点，约 **10 ms** 内返回结果（而 Vivado XSim 仿真需要约 3.6 秒，速度肉眼可辨）。
3. **板载 4 位数码管 + LED 同步刷新**：每次网页算出新结果，Basys3 数码管同步更新（`SW[1:0]` 切换：`00` 显示 `elapsed_cycles`，`01` 显示工作区与 `|Av|`，`10` 显示 `Ri`，`11` 显示 `Ro`）；`LED[0]` 亮表示计算完成，`LED[1]` 随串口收发闪烁，`LED[2]` 表示放大区，`LED[3]` 表示坏帧/CRC 错误。
4. **逐拍周期数与精度核对**：真机回传的 `elapsed_cycles`（如共射旁路预设 = **754 拍**，折算 100 MHz 耗时 `7.54 µs`）与 Vivado RTL 仿真逐拍一致；网页底部展开即可查看原始 TX/RX 十六进制报文、CRC-16 以及 RISC-V binary32 vs Python float64 的逐项误差（约 `1e-7` 量级）。

---

## 六、两种架构对比：当前方案 vs“实时编译并灌入 IMEM”

| 对比维度 | 当前实现（固定机器码 + 传参） | 进阶方案（HTML → C → 汇编 → 机器码 → 写 IMEM） |
|---|---|---|
| **网页点击后发生什么** | 打包 56B 参数 → UART 写 `dmem` → CPU 跑已烧录的 `imem` | 参数写入 C 模板 → GCC 编译 `.s` → 汇编转 `.hex` → UART 写 `imem` → CPU 执行 |
| **响应速度** | 极快（真机约 10 ms） | 较快（编译 ~300 ms + 1.2 KB 串口下发 ~110 ms，总计 < 1 s） |
| **硬件需求** | `imem` 为只读 ROM（综合初始化） | 给 `imem` 增加 1 个写口（`cpu_reset=1` 时允许 UART 写入指令） |
| **适用场景** | 更贴近真实嵌入式/MCU 工作模式，交互流畅 | 教学展示极佳，能把“C → 汇编 → 机器码 → FPGA 执行”整条编译链路实时可视化 |

如果后续想升级为“实时编译并动态灌入 `imem`”，只需要改三处：
1. 在 `top_uart_spice.v` 中将 `imem` 改为 `cpu_reset=1` 时可由 UART 写入的 RAM；
2. Python 后端收到参数后，渲染参数头文件并调用 `riscv-none-elf-gcc -S`（保留 `.s` 汇编给前端展示）和链接脚本生成 `.bin` + 审计；
3. UART 请求帧携带机器码长度与指令流，写完 `imem` 并校验 CRC 后再释放 `cpu_reset`。

---

## 七、快速上手命令

在应用根目录 `D:\Homework\DC\Projects\SimpleSpice` 下执行：

```powershell
# 1. 启动本地可视化页面（打开 http://127.0.0.1:8765/）
.\webapp\run_webapp.ps1

# 2. 修改 C 代码后重新编译并执行 49 条指令白名单审计
.\software\build_simple_spice.ps1

# 3. 跑 12 组电路回归测试（对比 RISC-V CPU 与 Python float64 参考模型）
python -B verification/regression.py

# 4. 综合并生成 Basys3 UART 真机位流（自动检查 100 MHz 时序收敛）
New-Item -Force -ItemType Directory build/uart_spice | Out-Null
Push-Location build/uart_spice
try { vivado -mode batch -source ../../scripts/build_uart_bitstream.tcl } finally { Pop-Location }

# 5. 将位流下载到 Basys3 SRAM（需先连接开发板）
vivado -mode batch -source scripts/program_uart_sram.tcl
```

> **提示**：使用 Basys3 真机模式前，需在运行服务的 Python 环境中安装 `pyserial`（`python -m pip install pyserial==3.5`），然后在网页右上角切换为 **Basys3 真机 (UART)** 并选择对应 `COM` 口即可。
