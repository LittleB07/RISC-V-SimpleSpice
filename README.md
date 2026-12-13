# Project5 · 五级流水线 RISC-V CPU

面向 Basys 3 的 Vivado 2019.1 工程，包含 37 种 RV32I 基本指令、8 种 RV32M 乘除及取余指令，以及 4 种使用整数寄存器的单精度浮点指令。

## 打开工程

将解压后的 Project5 目录放在英文短路径下，打开 [Project5.xpr](Project5/Project5.xpr)。综合顶层为 top，默认仿真顶层为 tb_classroom。执行 Run Behavioral Simulation 可在一次 XSim 会话中运行 16 个分类程序。

在仓库根目录执行下列命令可以重新计算参考结果并逐周期核对仿真日志。需要 Windows PowerShell、Vivado 2019.1、Python 3 和 NumPy。

~~~powershell
.\Project5\verification\run.ps1 -Family all
~~~

本版定向程序在 XSim 中覆盖 49 种指令，共核对 61 次非零寄存器写回。查看[运行记录](Project5/verification/results/summary.json)、[逐条结果](Project5/verification/results/instruction_results.md)和[测试与波形说明](Project5/verification/README.md)。

## 目录

| 路径 | 内容 |
|---|---|
| Project5/Project5.srcs/sources_1/new | Verilog RTL 和板上应用机器码 riscvtest.txt |
| Project5/Project5.srcs/constrs_1/new | Basys 3 引脚和时钟约束 |
| Project5/Project5.srcs/sim_1/new | 仿真顶层、指令封装、16 个分类测试程序和参考数据 |
| Project5/verification | 参考模型、结果检查、波形配置和运行脚本 |
| software | 24 个节点的最短路径示例、启动代码和编译脚本 |

如需重新编译板上程序，运行 .\software\build_shortest_path.ps1 -ToolBin '工具链的 bin 目录'，将生成的 shortest_path_riscvtest.txt 复制到 Project5/Project5.srcs/sources_1/new/riscvtest.txt。直接打开工程可使用已有镜像。
