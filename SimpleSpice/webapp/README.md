# SimpleSpice 使用说明

在 `SimpleSpice` 目录执行以下命令，再在浏览器打开 [本地电路分析页面](http://127.0.0.1:8765/)。

```powershell
.\webapp\run_webapp.ps1
```

选择共射、共基或共集电路，选择教学预设或修改元件参数，点击“在 RISC-V CPU 上运行仿真”。页面在输入框旁标注单位，在原理图中标注电阻和直流测量值。修改输入会清除上次的测量值。展开“逐项精度对比”和“原始内存数据”可以核对每一个输出字。服务只监听本机。使用前台启动脚本时，可按 Ctrl+C 结束服务。可以用 `-Port` 指定端口。

## 编译和复测

以下命令均从仓库的 `SimpleSpice` 目录执行。默认使用同一仓库下的 `Project5/Project5.srcs/sources_1/new`。也可以用 `CPU_ROOT` 指定 CPU 工程目录。

网页每次运行只生成 `build/latest/params_gen.h`，其中包含 13 个参数宏和防止常量折叠的 `image_operand`。GCC 直接使用 `software/` 下的静态 C 文件、启动文件和链接脚本。请勿在 `software/` 放置同名参数头文件。旧版构建目录中的源码副本不参与编译。下载菜单中的 C 源码取自 `software/simple_spice.c`，其他五项取自 `build/latest/`。

网页运行需要 RISC-V GCC。重启 Python 服务并刷新网页即可，不需要更新位流。单独执行 `software/build_simple_spice.ps1` 时会用回归测试的默认 CE 参数调用同一编译器，并更新 Vivado 使用的默认初始化镜像。网页运行不会更新该镜像。

### 在 Basys3 上执行

1. 用 USB 数据线连接 Basys3 的 J4（PROG）并通电。在 Vivado Hardware Manager 连接板卡，选择 `xc7a35t`，通过 **Program Device** 下载 [UART 专用位流](../build/uart_spice/top_uart_spice.bit)。该操作替换 FPGA 当前运行的配置，断电后失效。
2. 启动网页后，在顶栏选择 **Basys3 真机 (UART)**，刷新并选择板卡对应的 COM 端口。串口驱动使用 pyserial 3.5。如果枚举失败，请在运行服务的 Python 环境执行 `python -m pip install pyserial==3.5`。J4 同时提供 JTAG 下载和 UART 通信。[Basys3 官方引脚表](https://github.com/Digilent/digilent-xdc/blob/master/Basys-3-Master.xdc)
3. 选择一个放大器预设并点击 **在 Basys3 上运行**。核对网页显示的串口、波特率、周期和签名，再展开 TX/RX 报文。切换到 XSim 可以用相同参数核对结果和周期。网页中的指令字数来自本地镜像。
4. 现场演示时，保持元件参数不变并连续运行两次，观察两个随机 nonce 和各自的 CPU 签名。按住板上的 BTNC，再点击运行并保持按住超过两秒，网页应报告接收超时。释放 BTNC，重新点击即可再次运行。建议同时观察 LED、数码管以及实际使用的位流文件。

从 `SimpleSpice` 目录执行以下命令可重建位流并运行串口波形测试。实现脚本在独立目录暂存 SimpleSpice 机器码，100 MHz 建立和保持时间均满足要求后生成位流。

```powershell
.\software\build_simple_spice.ps1
New-Item -Force -ItemType Directory build/uart_spice | Out-Null
Push-Location build/uart_spice
try { vivado -mode batch -source ../../scripts/build_uart_bitstream.tcl } finally { Pop-Location }
python -B verification/uart_waveform.py
```

已获得板卡使用许可时，也可以执行 `vivado -mode batch -source scripts/program_uart_sram.tcl` 下载位流。网页服务启动后，执行 `python -B verification/board_compare.py --port COM3 --report board-results.json` 会发送 12 组真实请求，使用各次返回的 nonce 再运行 XSim，比较全部输出字和周期数。请按实际端口号替换 COM3。

### UART 帧与板上显示

串口为 115200 bps、8N1。所有 32 位字和帧尾 CRC 使用小端序。CRC-16/CCITT-FALSE 的初值为 0xFFFF，多项式为 0x1021，无反射，最终异或值为零。CRC 覆盖帧头之后的负载。请求为 `AA 55 | 02 | 字数(uint16) | nonce | N 个机器码字 | CRC16`，共 11+4N 字节。响应的 88 字节依次为 `55 AA | elapsed_cycles | 20 个输出字 | CRC16`。

中央按键通过同步器冻结 CPU 并中止收发。LED0 表示 CPU 完成，LED1 将串口活动脉冲展宽至约 50 ms，LED2 表示 ACTIVE，LED3 表示接收校验或帧格式错误。有效请求或复位清除错误灯。

| SW1、SW0 | 四位数码管 |
|---|---|
| 00 | 本次执行周期的十进制数值，上限 9999 |
| 01 | 电压增益，负号占一位，自动选择小数点位置 |
| 10 | 输入电阻（千欧），自动选择小数点位置 |
| 11 | 输出电阻（千欧），自动选择小数点位置 |

截止、饱和时交流指标分别显示 1--- 和 2---。计数从 CPU 释放复位后的第一个上升沿开始，包含写入完成标志的上升沿。电脑打开串口、发送和接收报文的耗时另行统计。

固件在写入完成标志前执行 `nonce ^ status ^ raw_Av ^ raw_Ri ^ raw_Ro ^ MAGIC`，其中三个浮点量直接使用内存中的 32 位字。主机用本次随机 nonce 和实收数据重算签名。这个检查可以识别旧响应；具有协议知识的设备也能计算相同的异或值。判断计算来源还依赖受信任的位流、物理端口、按键实验及板上和仿真结果的逐字核对。

环境为 Windows、Python 3.10 或更新版本和 Vivado 2019.1。XSim 后端和参考程序使用 Python 标准库，真机串口模式使用 pyserial。网页每次运行都重新编译。

```powershell
.\software\build_simple_spice.ps1
.\webapp\run_webapp.ps1
# 仅验证编译器、参数差异和六个下载接口，无需板卡或 Vivado
python -B verification/test_compiler.py
# 在另一个 PowerShell 窗口执行回归
python -B verification/regression.py --report verification/results.md
# 单独验证指令审计、输入范围和真实 CPU 超时处理
python -B verification/test_driver.py
```

编译脚本接受 `-ToolBin` 或环境变量 `RISCV_TOOL_BIN`。本次使用 GCC 15.2.0 的 xPack 发行版，位于工作区 `.tools/simple-spice/xpack-riscv-none-elf-gcc-15.2.0-1/bin`。如需更改 Vivado 目录，在启动服务前设置 `VIVADO_BIN` 为包含三个 Vivado 批处理程序的目录。[工具链安装说明](https://xpack.github.io/dev-tools/riscv-none-elf-gcc/install/)

`startup.S` 从地址零开始执行，设置 `sp=4096` 后调用 C 入口。链接脚本限制指令空间，禁止需要另外初始化的数据段。编译脚本生成 ELF、BIN、反汇编和逐字十六进制镜像；检查运行库符号，并对每个指令字的操作码、功能位和浮点舍入位进行白名单检查。当前反汇编器在整数架构声明下可能用 `.insn` 显示浮点指令。审计直接解码对应的 32 位字。

后端在 `build/sim/simple_spice/` 中加载镜像并保存快照、输入、输出和 `spice.log`。快照键包含 RTL、专用仿真顶层和 Vivado 工具路径及时间戳。首次执行会编译和展开 RTL，后续请求复用快照。服务在多个请求之间串行使用仿真目录。每次仿真都要重新写入指令镜像和 nonce、启动 XSim 并观察处理器写入完成标志。超过 50,000 个时钟周期时，仿真顶层终止运行。页面显示仿真器错误日志。

## 直流模型

三种电路都使用分压偏置的 NPN 晶体管。直流分析将耦合电容和旁路电容开路。以下公式使用 V、A、Ω、S。符号 $a\parallel b$ 表示并联电阻。

- $V_{th}=V_{cc}R_{b2}/(R_{b1}+R_{b2})$，$R_b=R_{th}=R_{b1}\parallel R_{b2}$。
- $V_{th}\le V_{BE}$ 时截止，$I_B=I_C=I_E=0$，$V_B=V_{th}$，$V_E=0$，$V_C=V_{CE}=V_{cc}$。
- $V_{th}>V_{BE}$ 时，先计算 $I_B=(V_{th}-V_{BE})/[R_b+(\beta+1)R_E]$，$I_C=\beta I_B$，$I_E=(\beta+1)I_B$。$V_E=I_E R_E$，$V_B=V_E+V_{BE}$，$V_C=V_{cc}-I_C R_C$，$V_{CE}=V_C-V_E$。
- 当上述估算得到 $V_{CE}\le 0.2$ V，采用恒压降饱和模型。令 $V_s=0.2$ V，由 $I_B+I_C=I_E$ 解得 $V_E=[(V_{th}-V_{BE})/R_b+(V_{cc}-V_s)/R_C]/[1/R_b+1/R_C+1/R_E]$。再以 $V_B=V_E+V_{BE}$、$V_C=V_E+V_s$ 计算 $I_B=(V_{th}-V_B)/R_b$、$I_C=(V_{cc}-V_C)/R_C$、$I_E=V_E/R_E$。界面允许共集电路取 $R_C=0$；此时集电极直接接电源，在本应用允许的偏置范围内可以排除饱和。

## 中频小信号模型

放大区使用混合 π 模型。耦合及已接入的旁路电容视作交流短路。$g_m=I_C/V_T$，$r_\pi=\beta/g_m$，$r_e=V_T/I_E$，$g_\pi=1/r_\pi$。$V_A>0$ 时 $r_o=V_A/I_C$，$g_o=1/r_o$；$V_A=0$ 时 $r_o=\infty$，$g_o=0$。受控电流 $g_m(v_b-v_e)$ 从集电极流向射极。[Purdue ECE 255 小信号模型讲义](https://engineering.purdue.edu/wcchew/ece255s18/ece%20255%20s18%20latex%20pdf%20files/ece255Lecture_12_Feb22_BJT_Small_Signals.pdf)

$A_v=v_o/v_i$ 和 $R_i$ 包含负载 $R_L$ 的影响。三种拓扑都有 $A_{vs}=A_v R_i/(R_i+R_s)$。页面显示的增益分贝值为 $20\log_{10}|A_v|$。测量 $R_o$ 时移除负载、将独立信号源置零，并保留 $R_s$。

令 $L=R_C\parallel R_L$，$t=1/(1+g_o L)$，$Z_c=Lt$，$g_e=1/R_E$，$Y=g_e+g_\pi+(g_m+g_o)t$。为写出集电极输出电阻，令 $u=Z_e/(r_\pi+Z_b)$，其中 $Z_e$、$Z_b$ 为测试时射极、基极的对地电阻。定义

$$R_{out,c}(Z_e,Z_b)=\left[1/R_C+g_o(1+u)/(1+g_oZ_e+(1+\beta)u)\right]^{-1}.$$

| 电路和条件 | $A_v$ | $R_i$ | $R_o$ |
|---|---|---|---|
| 共射，射极旁路 | $-g_m Z_c$ | $R_b\parallel r_\pi$ | $R_C\parallel r_o$ |
| 共射，保留射极负反馈 | $Z_c(g_o g_\pi-g_m g_e)/Y$ | $R_b\parallel[r_\pi Y/(g_e+g_o t)]$ | $R_{out,c}(R_E,R_b\parallel R_s)$ |
| 共基，基极交流接地 | $(g_m+g_o)Z_c$ | $1/Y$ | $R_{out,c}(R_E\parallel R_s,0)$ |
| 共集，集电极交流接地 | $G/(G+Y_E)$ | $R_b\parallel[r_\pi(1+G/Y_E)]$ | $[1/R_E+g_o+(1+\beta)/(r_\pi+R_b\parallel R_s)]^{-1}$ |

共集公式中 $G=g_m+g_\pi$，$Y_E=1/R_E+1/R_L+g_o$。当 $R_C>0$，共集原理图在集电极处接入交流旁路电容，直流偏置仍计入 $R_C$。截止区和饱和区的交流字段用安静 NaN 标记，界面显示“—”。

## 数据内存接口

以下为字节地址，各字段依次占用 4 字节。内存为小端序，十六进制文件每行按最高有效数字在左的方式显示一个 32 位字。输入使用 SI 单位。

| 起始地址 | 内容（按照地址递增） |
|---|---|
| `0x100` | 保留 13 个字。电路参数编入指令，CPU 不从此处读取参数 |
| `0x134` | uint32 随机 nonce，由 UART 桥写入 |
| `0x200` | `status`，uint32，ACTIVE=0、CUTOFF=1、SATURATION=2 |
| `0x204` | `Vth Rth Ib Ic Ie Vb Ve Vc Vce gm rpi re ro Av Avs Ri Ro`，binary32 |
| `0x248` | 输出魔数 `0x53504345` |
| `0x24C` | CPU 计算的 uint32 签名 |
| `0x014` | 程序写完所有输出后写入 `0x0000600d` |

100 MHz 折算时间等于周期数除以 100，单位为微秒。XSim 模式额外显示仿真调用耗时，Basys3 模式额外显示串口通信总耗时。

## 旧版实测记录（不代表当前编译结果）

UART 波形测试使用主机实时生成的随机数，串口收发均按每位 868 个 100 MHz 时钟周期仿真。仿真顶层用第二个独立 CPU 实例读取同一组输入，核对全部 20 个输出字和执行周期。主机解码器另行核验实收字节的 CRC 和签名。下表记录迁移前的一次 XSim 测试。每次重新运行会生成新的 nonce 和签名。

| 输入 | nonce | CPU 签名 | 周期 |
|---|---|---|---:|
| 共射旁路 | 3F175255 | AF262F15 | 754 |
| 相同共射参数 | 78FDA947 | E8CCD407 | 754 |
| 共集饱和 | 4699D7F7 | 6A0994B0 | 593 |

冻结期间发送有效帧、解除冻结后发送坏 CRC 帧，两次均未启动 CPU 或产生响应。坏 CRC 点亮错误灯。放大区与饱和区均核对了四种开关显示模式的段选和位选输出。[串口波形测试日志](../build/sim/uart_waveform/link.log) · [实际 TX 线解码所得字节](../build/sim/uart_waveform/responses.hex)

- 本次使用 Vivado 2019.1 和 GCC 15.2.0。含 nonce 签名的二进制镜像 SHA-256 为 `4494a7a4457c66cf7d6f0f8d70a27d4bb59d59f04b0472d4071650252d4fd3bc`。302 个指令字共 1208 字节，使用白名单中的 19 种指令。静态镜像含 41 条 FADD.S、7 条 FSUB.S、31 条 FMUL.S、44 条 FDIV.S。
- UART 独立顶层布线后的 WNS 为 +0.327 ns，WHS 为 +0.018 ns，时钟约束为 10.000 ns。位流 SHA-256 为 `76b3d3f464cb4f95c80c2e65b14174e9590062072015e9fde1f1ec0aba3aedf5`。[布线后时序报告](../build/uart_spice/routed_timing.rpt)
- 12 组人工选择的教学用例通过 HTTP 进入 XSim，Python 使用相同的 binary32 输入，在 float64 下独立建立三节点导纳矩阵，施加端口电压或注入测试电流。每组的状态、17 个数值字段、周期数和原始字见[逐项实测记录](../verification/results.md)。这些用例覆盖表中列出的参数组合，尚未穷举全部合法输入；数值接近工作区分界时，单精度舍入可能影响判定。
- 原有 `tb_cpu.v` 的四组最短路径回归全部通过。输入 0、9、23、31 分别消耗 41255、41123、41164、41475 个周期。
- 在独立仿真目录向 CPU 加载人工编写的无限循环指令，实测 50,000 个周期后终止，HTTP 返回 500，响应中含 XSim 超时日志。非法指令、过大镜像和无效输入的拒绝测试均通过。该无限循环仅用于验证超时处理。
- Chrome 实际操作验证了三种拓扑的仿真按钮、节点标注、原始输出和参数变更后清除旧结果。共集饱和预设显示无效增益；断开浏览器连接后再次运行，页面显示请求失败。390 像素宽度下页面没有横向溢出。
- 原有 UVM 脚本按默认种子 20261204 实测 2181 组，2178 组通过，3 组失败。失败均为 FMUL.S 边界用例 #153、#162、#165。前两组将最小正、负正规数分别乘以 `0x3f7fffff`，第三组将 `0x80800001` 乘以相同乘数。比对程序期望最小正规数，实际写回带对应符号的零。原始日志位于 CPU 工程的 `RISCV_CPU.sim/uvm/supported-20261209-155104-deaf1f/results.log`。
