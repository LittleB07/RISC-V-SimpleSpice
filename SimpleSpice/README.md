# SimpleSpice 共射电路镜像

可直接下载 [Windows XSim 复现包](dist/SimpleSpice-embedded-CE-XSim.zip)，解压后按包内说明运行。包内包含固件、CPU RTL、原始运行日志和指令审计结果。

从当前分支的仓库根目录运行时，请使用 Windows PowerShell、Python 3.9 或更高版本和 Vivado XSim。脚本根据应用目录解析 `CPU_ROOT`，这里的 `..` 指向仓库根目录。若 Vivado 安装在其他位置，请设置 `VIVADO_BIN` 指向实际的 bin 目录。

```powershell
$env:CPU_ROOT = '..'
python -B .\SimpleSpice\build\embedded_ce\run_image.py
```

[参数文件](build/embedded_ce/params.json)指定一组 9 V 共射放大电路参数。该镜像在 RTL 仿真中用 747 个时钟周期完成计算。测试将两组不同的输入写入旧参数区，并在 CPU 访存和浮点单元的启动信号上采样。每次运行还会核验随机 nonce 的返回签名。[完整运行记录](build/embedded_ce/report.json)

重新编译时，将 `RISCV_TOOL_BIN` 设置为包含 `riscv-none-elf-gcc.exe` 的目录，再从仓库根目录执行 `python -B .\SimpleSpice\build\embedded_ce\build_image.py`。现有固件使用 GCC 15.2.0 构建，通过 49 条指令白名单审计。[逐字机器码](build/embedded_ce/simple_spice_riscvtest.txt) · [审计报告](build/embedded_ce/audit.txt)
