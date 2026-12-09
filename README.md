# RISC-V 五级流水线 CPU（Basys3）

这个工程在 Basys3 上实现了单发射五级流水线 CPU，使用 Vivado 2019.1，目标器件为 `xc7a35tcpg236-1`。本次预览版保留了 16×16 整数矩阵乘法演示，加入使用通用寄存器的单精度浮点加、减、乘、除，以及逐指令 UVM 测试。

## 运行预览版

在 Vivado 中打开 `RISCV_CPU.xpr`，选择 **Run Behavioral Simulation**，再执行 `run all`。默认仿真顶层 `tb_sw16` 装入矩阵乘法程序，逐一比较 CPU 写入内存的 256 个结果。

在已配置 Vivado 2019.1、Python 和 NumPy 的 PowerShell 中，从工程根目录运行以下命令。第一条测试全部 49 条指令，第二条单独检查浮点乘法并保存波形。

```powershell
.\verification\uvm\run.ps1 -Suite all -Seed 20261209
.\verification\uvm\run.ps1 -Instruction FMUL.S -Seed 20261209 -Wave
```

2026 年 12 月 9 日的全量仿真通过 2178/2181 组。45 条整数指令的 1125 组全部通过。`FMUL.S` 在最小正规数附近有三组结果与参考模型不同，因此全量测试会报告失败。[验证记录](verification/uvm/验证记录.md) · [复跑说明](verification/uvm/README.md) · [浮点单元说明](FPU_实现指南.md)

## 文件

- `RISCV_CPU.xpr`：Vivado 工程；顶层为 `top`。
- `RISCV_CPU.srcs/sources_1/new/`：RTL 和板上烧录的 `riscvtest.txt` 指令镜像。
- `RISCV_CPU.srcs/constrs_1/new/basys3_display.xdc`：Basys3 引脚和时钟约束。
- `RISCV_CPU.srcs/sim_1/new/tb_cpu.v`：最短路径功能与周期数仿真；`tb_all.v` 用于指令测试。
- `software/shortest_path.c`、`startup.S`、`build_shortest_path.ps1`：C 程序、启动入口和编译脚本。
- `software/shortest_path_riscvtest.txt`：供 Vivado 仿真读取的机器码，与当前板上指令镜像一致。

## 编译并更新指令镜像

需要 Windows PowerShell 和 `riscv-none-elf-gcc` 工具链。于工程根目录执行：

```powershell
.\software\build_shortest_path.ps1 -ToolBin 'D:\path\to\riscv-toolchain\bin'
```

脚本生成 `software/shortest_path_riscvtest.txt`、ELF、BIN 和反汇编，检查程序不含当前方案未使用的除法/取余指令。重新生成 bitstream 前，将生成的文本镜像复制到 `RISCV_CPU.srcs/sources_1/new/riscvtest.txt`。Vivado 综合从后一个文件初始化指令存储器；仅更新 C 文件或运行仿真不会更新已经生成的 bitstream。

## 仿真和上板

在 Vivado 中打开 `RISCV_CPU.xpr`，设 `tb_cpu` 为仿真顶层，运行 `Run All`。测试比较 Floyd–Warshall 参考结果与 CPU 运行 Dijkstra 的输出，并打印各起点周期数。若 Vivado 未找到 `shortest_path_riscvtest.txt`，将 `software/shortest_path_riscvtest.txt` 加入仿真源并标记为 Memory Initialization File。

板上先用 `SW6:0` 选择起点并按住复位，再松开复位等待 LED0 亮。随后 `SW4:0` 选择终点（0–23）；`SW8:7` 选择数码管显示：`00` 起点、`01` 起点到终点距离、`10` 运行时间（微秒）、`11` 全部 24 个节点的最短距离总和。详细验证数据和内存映射见 [software/SHORTEST_PATH.md](software/SHORTEST_PATH.md)。

早期整数版本在 50 MHz 下演示最短路径时，起点 0 到终点 16 的距离为 4，全部距离总和为 508，用时约 736 微秒。本预览版的浮点逻辑尚未测量上板时序。
