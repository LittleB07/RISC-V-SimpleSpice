# Project5 指令验证

## 在 Vivado 中运行

1. 把 Project5 放在英文短路径下，用 Vivado 2019.1 打开 Project5.xpr。
2. 在 Simulation Sources 确认仿真顶层为 tb_classroom，执行 Run Behavioral Simulation。运行时间已设为 all。
3. 等待控制台显示 ALL_TESTBENCHES_COMPLETED。若仿真提前退出，请检查第一处 fatal 或 MISMATCH。单独测试某一类时，可把对应的 tb_*.v 设为顶层，完成后切回 tb_classroom。

综合顶层为 top，器件为 xc7a35tcpg236-1。Project5.srcs/sources_1/new/riscvtest.txt 是最短路径应用的程序镜像。测试平台只在仿真复位期间装入各组指令，不会改写该文件。

## 在 PowerShell 中自动比对

在 Project5 目录中执行以下命令。需要 Python 3、NumPy 和 Vivado 2019.1。其他安装位置可以用 -VivadoBin 指定。

~~~powershell
.\verification\run.ps1 -Family all
.\verification\run.ps1 -Family fadd
~~~

完整运行会在 Project5.sim/checks 下建立独立目录。course.log 保存取指、执行、写回、访存和流水线记录，course.wdb 保存原生波形。用 Vivado Tcl Console 执行 source {本次输出目录/open.tcl}，再执行 class_wave addsub 或 class_wave fmul 切换视图。

## 修改测试程序

Project5.srcs/sim_1/new 里有 16 个分类程序。tb_classroom.v 依次启动这些程序，classroom_cpu.v 提供指令封装、采样和写回检查。用 set_x 设置寄存器，再按执行顺序调用指令任务。

| 模块 | 测试内容 |
|---|---|
| tb_addsub、tb_logic、tb_shift、tb_compare、tb_upper | 整数算术、逻辑、移位、比较和高位立即数 |
| tb_word、tb_byte、tb_half | 字、字节与半字读写，装载后立即使用 |
| tb_branch、tb_jump | 条件分支、跳转及错误路径冲刷 |
| tb_mul、tb_div | 整数乘除、取余和多周期等待 |
| tb_fadd、tb_fsub、tb_fmul、tb_fdiv | 复用整数寄存器的单精度浮点运算 |

修改测试程序后，在 Project5 根目录执行 python -B verification/reference.py 更新工程中的 class_expected.mem，再启动 Vivado 仿真。PowerShell 脚本会在自己的运行目录重新计算参考值。

## 核对范围

reference.py 读取人工选定的指令与输入。vectors.py 按 RV32 指令语义计算整数结果，fp_reference.py 用单精度运算及项目的 DAZ、FTZ、RNE 和规范 qNaN 约定计算浮点结果。check_trace.py 比对机器码、写回、访存、分支、跳转、寄存器终值、内存终值和浮点握手。pipeline_check.py 核对前递、暂停、冲刷及多周期等待期间的状态。

results 目录记录本版定向测试的核对结果。summary.json 按指令种类统计，instruction_results.md 也包含验证数据依赖和跳转路径用的辅助指令，pipeline.json 记录观察到的流水线事件。测试范围限于这些输入和执行路径。
