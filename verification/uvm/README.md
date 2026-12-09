# 给 CPU 运行逐指令 UVM 仿真

在 Windows PowerShell 中进入工程根目录。本工程使用 Vivado 2019.1 自带的 XSim 和 UVM 1.2，以及 Python 3。运行时需要能找到 `xvlog.bat` 和 `python`。

```powershell
# 在下载的工程根目录运行
$env:Path = "C:\Xilinx\Vivado\2019.1\bin;$env:Path"
.\verification\uvm\run.ps1 -Instruction ADD
```

### 跟一条 ADD 指令

打开输出中的 `Run directory`。其中 `vectors.txt` 保存输入和预期值，`results.log` 保存 XSim 实际运行的日志。可以在日志里搜索 `ADD #0`、`[INSTRUCTION]` 和 `[RESULT]`。编号从 0 开始。

第 0 组要求 CPU 执行 `ADD x3, x1, x2`。测试程序用 `LUI` 和 `ADDI` 把 7 装入 x1，把 5 装入 x2，再跳到字节地址 `0x1C`。这个地址上的机器码是 `0x002081B3`。执行完成时应当看到如下写回。

| 仿真信号 | 第 0 组 ADD 的预期值 |
|---|---|
| `bus.wb_pc` | `0x1C`，正在写回的那条指令的地址 |
| `bus.wb` | 1，寄存器写入有效 |
| `bus.rd` | 3，即 x3 |
| `bus.wb_value` | `0x0000000C`，即 12 |

在 [tb_uvm.sv](tb_uvm.sv) 中可以看到这四个信号各自连接到队友 CPU 的哪个端口。`wb_pc` 由该条指令随流水线传到写回级的 `PCplus4W` 减 4 得到。看波形时，用这个地址找 ADD 的写回周期；同一周期取指级已经在读取后面的指令。

### 在 Vivado 里看写回波形

执行 `.\verification\uvm\run.ps1 -Instruction ADD -Wave`。在 Vivado 的 Tcl Console 输入 `open_wave_database {完整运行目录/cpu.wdb}`，把花括号里的内容换成脚本打印的目录和文件名。展开 `tb_uvm/bus`，把 `clk`、`wb_pc`、`wb`、`rd`、`wb_value` 加入波形。查看第一组用例中 `wb_pc=0000001C` 的周期，下降沿写入 x3，数据为十六进制 `0000000C`。

### 运行哪些指令

| 在工程根目录执行 | 测试内容 |
|---|---|
| `.\verification\uvm\run.ps1` | 当前本地 CPU 的 49 条指令 |
| `.\verification\uvm\run.ps1 -Suite integer` | 45 条整数指令，包括乘法、除法和取余 |
| `.\verification\uvm\run.ps1 -Suite float -Seed 20261209` | 四条浮点指令，包括连续两次使用同一个浮点单元 |
| `.\verification\uvm\run.ps1 -Instruction FMUL.S -Seed 20261209 -Wave` | 单独运行浮点乘法并记录波形 |
| `.\verification\uvm\run.ps1 -Instruction LB` | 单独验证一条指令，可将 LB 换成其他助记符 |
| `.\verification\uvm\run.ps1 -Suite division` | 整颗 CPU 执行 DIV、DIVU、REM、REMU |
| `.\verification\uvm\run.ps1 -Suite all` | 在同一次仿真中测试选定 RTL 支持的全部指令 |
| `.\verification\uvm\run.ps1 -Suite divider` | 直接给无符号除法器输入被除数、除数和启动信号，检查商、余数和完成信号 |

每条整数指令有 13 组固定输入和 12 组固定种子生成的输入。访存地址、跳转目的地和部分立即数按用例编号选取。更换种子可以使用 `-Seed 1234`。每次运行都会创建独立目录，其中 `rtl-sha256.txt` 记录实际编译的 RTL 文件及其指纹。同名指令使用相同种子即可复现相同输入。

### 怎样检查浮点结果

浮点组使用 NumPy，在运行脚本的 Python 环境中执行 `python -c "import numpy"` 可以检查是否已安装。每条浮点指令有 264 组输入，涵盖正负零、无穷、NaN、次正规数、最小正规数附近的舍入，以及指数相近和相差较大的操作数。[参考模型与操作数](fp_reference.py)

例如第 0 组 `FMUL.S` 计算 `1.5 × 2.0`。指令从 x1、x2 读出 `0x3FC00000`、`0x40000000`，应写回 x3=`0x40400000`（3.0）。下一条指令立即读取这个结果。奇数编号的用例还会连续执行第二条同类浮点指令。监视器同时记录启动、完成和等待期间的流水级状态。

预期位模式由 NumPy 的单精度运算产生。按项目约定，输入次正规数先转为同符号零，结果按最近偶数舍入到单精度，再把次正规结果转为同符号零。NaN 统一为 `0x7FC00000`。测试使用 `rm=000` 和项目中按最近偶数处理的 `rm=111`。本组未覆盖其他舍入模式或浮点异常标志。[项目浮点设计说明](../../FPU_实现指南.md)

复测 GitHub 整数版本时，在同一工程根目录运行 `.\verification\uvm\run.ps1 -Suite integer -Seed 20261209 -RtlDir '另一份工程的 RTL 目录'`。目录应当是该版本包含 `top.v` 和 `riscvtest.txt` 的 `sources_1/new`。

### 测试程序怎样判断结果

1. [vectors.py](vectors.py) 的 `make_case` 编码指令，并根据 RISC-V 规则计算预期结果。以算术指令为例，`arithmetic` 直接对输入的整数计算。这里的规则、程序布局和固定输入都是人工编写的。
2. [cpu_test.svh](cpu_test.svh) 的 `program_sequence` 读取用例。`cpu_driver` 在复位期间装入机器码，释放复位，让 CPU 执行 100 个时钟周期。
3. `cpu_monitor` 采样 CPU 实际产生的写回和访存信号。`cpu_scoreboard` 按顺序比较每次非零寄存器写回的指令地址、寄存器编号和数据，还会检查这些寄存器最后保存的值。
4. 分支程序在不同地址写入不同的寄存器。跳错地址、漏掉该执行的指令或执行了本应跳过的指令，会改变写回记录。JAL 和 JALR 还要写回正确的返回地址。读取指令检查访存地址和扩展后的结果，存储指令检查字节使能、写入数据、写入后的整个内存字和左右相邻的内存字。
5. `[CASE_FAIL]` 会打印指令名、用例编号、机器码、两个输入及差异。`expected` 是参考值，`actual` 是硬件观测值。`[INSTRUCTION]` 汇总每条指令的通过和失败数。任一用例失败或仿真未正常结束，脚本均报错。

### 自己添加一组输入

例如要验证 `SUB` 执行 `0 - 1` 时是否得到 `0xFFFFFFFF`，在 [vectors.py](vectors.py) 的 `edge` 列表末尾添加 `(0, 1)`，再运行 `.\verification\uvm\run.ps1 -Instruction SUB`。这样会多运行一组用例，参考值仍由 `arithmetic` 计算。需要观察一次字节写入时，可以运行 `-Instruction SB`，查看 `bus.addr`、`bus.lanes` 和 `bus.word_at_base`。

这套用例覆盖正常取指、自然边界上的访存、分支的两个方向、跳转和整数运算。异常处理、跨字访存、所有寄存器组合以及全部 32 位输入仍有未验证的情况。

指令语义参考 [RV32I 基础整数指令](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html) 和 [M 扩展](https://docs.riscv.org/reference/isa/v20260120/unpriv/m-st-ext.html)。
