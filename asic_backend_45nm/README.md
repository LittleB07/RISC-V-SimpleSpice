# RISC-V FPU CPU (`datapath`) — 45nm ASIC 完整后端流程与签核总结（RTL → DC → Pre-PT → Innovus → Post-PT → GDSII）

本目录记录了将五级流水线 RISC-V CPU（RV32IM + Zfinx IEEE-754 单精度浮点加减乘除 + 64 项 BTB，顶层模块 `datapath`）在 **Cadence 45nm 通用标准单元库（`gsclib045`）** 下完成 **全流程 Synopsys + Cadence ASIC 后端物理实现与签核** 的完整报告、脚本与数据：

1. **工艺库预处理**：拷贝 `gsclib045` 的 `slow_vdd1v0` / `fast_vdd1v2` `.lib`，剔除旧版 `lc_shell` 报 `LIBG-105` 的 8 个未用 latch 单元（`TLATNSRX1/2/4/XL`、`TLATSRX1/2/4/XL`），编译生成 45nm `.db`；
2. **逻辑综合（Synopsys DC）**：在 **SS 最坏角（0.90 V, 125 ℃）** 下按 `100 MHz`（`10.0 ns`）完成综合；
3. **综合后静态时序分析（Synopsys PrimeTime Pre-Layout STA）**：SS / FF 双工艺角验证；
4. **物理实现与版图导出（Cadence Innovus 17.14）**：完成 Floorplan、Power Plan、Placement、CCOpt CTS、Post-CTS 优化、NanoRoute 详细布线、Filler 填充、物理验证，并导出布线后网表、`rc_worst`/`rc_best` 双角 SPEF、DEF 与 GDSII；
5. **布线后静态时序签核（Synopsys PrimeTime Post-Route STA）**：反标 100% Pin-to-Pin 寄生参数 SPEF 与真实传播时钟树，完成 SS+`rc_worst` 与 FF+`rc_best` 双角签核。

> **签核结论速览（严格区分“已通过项”与“真实残留违例”）**：
> - **✅ 物理签核完全通过**：`verify_drc = 0`、`verifyConnectivity = 0`、`checkPlace = 0`，成功导出 `datapath.gds`（47 MB）、`datapath.def.gz`（5.0 MB）、`datapath.postroute.v`（3.7 MB）及两份 SPEF（各 7.7 MB，Pin-to-Pin 反标率 **100.00%**）。
> - **✅ 标准 Post-Route STA（PrimeTime + 100% SPEF，未开 SI 串扰与 OCV derate）**：@ 100 MHz 下，SS+`rc_worst`（Setup `+0.08 ns` / Hold `+0.23 ns`）与 FF+`rc_best`（Setup `+8.20 ns` / Hold `+0.00 ns`）的 **Setup/Hold 时序违例均为 0**（Pre-Layout FF 角的 6,355 条 Hold 违例已清零）。
> - **⚠️ 真实残留违例（详见第 6 节）**：因跳过了 Innovus Step 08（`optDesign -postRoute`），设计中仍残留 **DRV 违例**（Post-Route PT SS 角 `1,114` 处 `max_transition` + `727` 处 `max_fanout`）以及 **Innovus 开启 SI 串扰 + OCV 下的 Setup 违例**（`WNS = -15.825 ns`，886 条路径，根因为浮点舍入链串联 45 级最小驱动 `XL` 单元受串扰拖慢）。

---

## 1. 实验环境与约束配置

| 项目 | 配置 |
| --- | --- |
| **顶层模块 (`DESIGN_NAME`)** | `datapath`（25 个纯可综合 Verilog-2001 文件，外置 IMEM/DMEM 总线接口，165 个顶层 I/O 端口） |
| **库编译工具** | Synopsys Library Compiler `C-2009.06-SP4`（剔除 8 个未用 `TLATNSR*`/`TLATSR*` 后零报错编译） |
| **逻辑综合工具** | Synopsys Design Compiler `N-2017.09-SP4`（`compile_ultra -timing_high_effort_script -no_autoungroup` + `optimize_netlist -area`） |
| **静态时序分析工具** | Synopsys PrimeTime `N-2017.12-SP2`（Pre-Layout & Post-Route SPEF 双阶段签核） |
| **布局布线工具** | Cadence Innovus `v17.14-s077_1`（9 层金属 Metal1–Metal9，8 核并行） |
| **目标工艺库** | Cadence 45nm `gsclib045`（`slow_vdd1v0_basicCells`：0.90 V, 125 ℃；`fast_vdd1v2_basicCells`：1.20 V, 0 ℃；库内默认 `max_transition = 0.28 ns`） |
| **RC 寄生模型** | Quantus QRC `rcworst`（125 ℃，xcap 因子 `1.22`）与 `rcbest`（0 ℃） |
| **时钟与 I/O 约束** | 单时钟 `clk`，周期 `10.0 ns`（`100 MHz`），`input/output delay max = 1.0 ns`，输入驱动 `BUFX4`，输出负载 `0.05 pF`，`max_fanout = 16`；Pre-CTS `uncertainty = 0.20 ns`，Post-CTS / Post-Route 启用 `set_propagated_clock` 并设为 `setup uncertainty = 0.15 ns`、`hold uncertainty = 0.05 ns` |

### 后端约束适配要点（Innovus 专用 `datapath_innovus.sdc`）
1. **解锁 CTS 时钟树综合**：DC 导出的 `datapath.sdc` 包含 `set_ideal_network -no_propagate [get_ports clk]`，会导致 Innovus CCOpt 报 `IMPCCOPT-2314` 并跳过时钟缓冲（`Buffers = 0`）。为此派生 `datapath_innovus.sdc` 移除该理想网络声明，成功建出 426 级时钟缓冲树。
2. **规避 Pre-CTS 缓冲器雪崩**：原 65nm 沿用的 `set_max_transition 0.2` 在 45nm SS（0.9 V/125 ℃）+ 真实连线 RC 下过于苛刻，会引发 `place_opt_design` 盲插 1.1 万+ `BUFX2` 导致合法化失败（`IMPSP-2021`）。改为对齐课程模板的 `0.40 ns` 后，Pre-CTS 与 CTS 阶段密度稳定在健康区间（72.16%）。

---

## 2. Design Compiler 45nm 逻辑综合结果（SS 最坏角 @ 100 MHz）

### 2.1 全局 PPA 汇总

| 指标 | 数值 | 备注 |
| --- | --- | --- |
| **目标综合角** | **SS 最坏角**（`0.90 V, 125 ℃`） | 直接按最坏角综合，驱动工具选用高速结构 |
| **总单元面积** | **81,110.4 µm²**（≈ **0.081 mm²**） | 组合 `46,335.5 µm²` (57.1%) + 时序 `34,774.9 µm²` (42.9%) |
| **标准单元总数** | **29,011** | 组合单元 `22,656` + 触发器 `6,355`（含 `3,410` Buf/Inv） |
| **总功耗估算（DC 0.9 V）** | **0.931 mW** | 动态功耗 `0.929 mW` + 静态漏电 `1.32 µW` |
| **Setup 关键路径延时** | **9.29 ns**（54 级逻辑） | 目标 `10.00 ns`，**Setup Slack = +0.44 ns (MET)**，WNS = 0，TNS = 0 |
| **关键路径起止点** | `alu/p_hl_reg_2_` → `PC/out_reg_31_` | 乘法部分积相加 → `ALUresultE` → 分支/跳转选择 → `PC` |
| **Hold / Latch 检查** | **0 违例 / 0 Latch** | 纯同步设计 |

### 2.2 子模块面积与功耗分布（DC 综合后 vs Innovus 布线后）

| 子模块 | 功能说明 | DC 面积 (µm²) | DC 面积占比 | DC 功耗占比 | Innovus 布线后面积 (µm²) | Innovus 单元数 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| **`btb`** | 64 项分支目标缓冲器（全寄存器阵列） | **38,859.4** | **47.9%** | **58.0%** | **45,038.7** | 14,683 |
| **`alu`（合计）** | 整数 ALU/乘除 + 完整 IEEE-754 FPU | **23,376.7** | **28.8%** | **14.7%** | **26,441.4** | 11,050 |
| └ `alu/u_fp_mul` | 单精度浮点乘法 | 5,303.4 | 6.5% | 3.5% | 5,762.7 | 2,379 |
| └ `alu/u_fp_addsub` | 单精度浮点加减 | 3,535.9 | 4.4% | 3.5% | 4,204.5 | 1,903 |
| └ `alu/u_fp_div` | 单精度浮点除法 | 2,486.0 | 3.1% | 3.0% | 2,610.5 | 1,034 |
| └ `alu/d` | 整数除法器 | 1,538.0 | 1.9% | 2.1% | 1,952.1 | 725 |
| └ 其余整数 ALU/乘法 | 整数运算与多路选择 | 10,513.4 | 13.0% | 2.6% | 11,911.6 | 5,009 |
| **`regf`** | 32×32 通用寄存器堆 | **11,150.6** | **13.7%** | **15.2%** | **13,105.8** | 4,516 |
| **其余逻辑 + 时钟树** | 五级流水线寄存器、控制、CTS 缓冲等 | **7,723.7** | **9.5%** | **12.1%** | **9,533.6** | 3,330 |
| **总计** | **`datapath`** | **81,110.4** | **100.0%** | **100.0%** | **94,119.4** | **33,579** |

---

## 3. Innovus 17.14 物理实现与物理签核（`gsclib045`）

### 3.1 物理实现流程与关键参数
- **Floorplan**：1:1 方形核心区，初始核心利用率 `60%`，四周留 `15 µm` 电源环边距；165 个顶层端口均布于左右两侧（`Metal5`）；自动插入 `ENDCAP`（`FILL1`/`FILL2`）与 `WELLTAP`（`DECAP8`，棋盘格间距 `70 µm`）。
- **Power Plan**：`Metal8`/`Metal9` 核心电源环（宽 `3.0 µm`，距 `1.5 µm`）+ `sroute` 自动打通 648 条 `Metal1` 标准单元电源轨 + `Metal8`/`Metal9` 电源条带（宽 `2.0 µm`，步距 `60 µm`）；电源规划阶段即实现 **0 DRC / 0 PG 连接性错误**。
- **Place & CTS & Post-CTS Opt**：使用 `CLKBUFX6/8/12/16` + `cts_2w2s` 双倍线宽线距 NDR（优选 `Metal5–Metal8`）完成 CCOpt 时钟树综合，随后在 SS+`rc_worst` / FF+`rc_best` 双角下执行 Post-CTS Setup & Hold 优化。
- **Route & Chip Finish**：NanoRoute 9 层金属详细布线（开启 Timing/SI 驱动、双通孔优化与 `ANTENNA` 二极管）；因 Step 08（`optDesign -postRoute`）在库 `0.28 ns` slew 约束下将局部密度推高至 93.2% 且迭代边际收益趋零，工程上选择从已存盘的健康节点 **`07_route.enc`**（密度 72.16%）直接进入 Step 09，完成 `FILL1–FILL64` 填充、Post-Route RC 提取、全套物理验证与数据导出。

### 3.2 物理版图与签核指标汇总

| 指标 | 数值 | 状态 / 备注 |
| --- | --- | --- |
| **Die 尺寸 / 面积** | `397.80 µm × 397.67 µm`（**`158,193.1 µm²` ≈ `0.158 mm²`**） | 含 `15 µm` 电源环留边 |
| **Core 尺寸 / 面积** | `367.80 µm × 367.65 µm`（**`135,221.7 µm²` ≈ `0.135 mm²`**） | 标准单元行区域 |
| **有效单元面积与门数** | **`94,119.4 µm²`**（`33,579` 标准单元 ≈ **`91,734` 等效门**） | 相对 DC 综合后增加 `16.0%`（含 CTS 426 缓冲器 + Hold/DRV 缓冲） |
| **核心利用率** | **`72.158%`**（填 Filler 后 `100.000%`） | 总物理实例 `71,929`（含 EndCap/WellTap/Filler） |
| **时钟树（CCOpt CTS）** | **`426` 个时钟缓冲器**（`CLKBUFX6:410, X8:9, X12:5, X16:2`） | SS 角 Insertion Delay `0.398~0.446 ns`，**Skew = `48 ps`**（标准差 `11 ps`） |
| **布线长度与通孔** | 总线长 **`817,469.0 µm`**（Metal1–Metal9）；`278,659` 信号通孔 + `12,272` 电源通孔 | `0` Glitch 违例 |
| **布线后全芯片功耗（0.9 V）** | **`3.321 mW`**（Internal `1.968` + Switching `1.350` + Leakage `0.0024 mW`） | 时钟树功耗 `0.700 mW`（占 **`21.09%`**）；总电容 `126.56 pF` |
| **`verify_drc`** | **`0 Viols`**（`No DRC violations were found`） | **PASS** |
| **`verifyConnectivity`** | **`0 Viols, 0 Wrngs`**（`Found no problems or warnings`） | **PASS** |
| **`checkPlace`** | **`Placed = 71,929, Unplaced = 0`**（`0` 违例） | **PASS** |
| **交付产物** | `datapath.gds` (47 MB)、`datapath.def.gz` (5.0 MB)、`datapath.postroute.v` (3.7 MB)、`datapath.rc_worst.spef.gz` (7.7 MB)、`datapath.rc_best.spef.gz` (7.7 MB) | 全部成功导出 |

---

## 4. 全链路时序签核对比（DC → Pre-Layout PT → Innovus → Post-Route PT）

> **时钟约束**：`100 MHz`（`10.0 ns`）。Post-Route PrimeTime 使用布线后网表 `datapath.postroute.v` + 真实传播时钟 + 两份独立提取的 SPEF（**Pin-to-Pin 线网反标率 `34,610 / 34,610 = 100.00%`**，剩余 15 条为无驱动悬空线）。

| 阶段 | 工具与签核角 | 时钟与寄生条件 | Setup 关键路径 / Slack | Setup 违例 | Hold 最短路径 / Slack | Hold 违例 | 时钟树延时 / Skew |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| **1. DC 综合** | DC `SS` (0.9V/125℃) | 理想时钟 / Wireload | `9.29 ns` / **`+0.44 ns`** | **0** | — / `0.00 ns` | **0** | 理想 |
| **2. Pre-Layout STA** | PT `SS` (0.9V/125℃) | 理想时钟 / 无 SPEF | `9.29 ns` / **`+0.44 ns`** | **0** | `0.25 ns` / **`+0.05 ns`** | **0** | 理想 |
| **2. Pre-Layout STA** | PT `FF` (1.2V/0℃) | 理想时钟 / 无 SPEF | `1.61 ns` / **`+8.18 ns`** | **0** | `0.05 ns` / `-0.15 ns` | 6,355 | 理想 |
| **3. Innovus Post-Route** | Innovus `SS+rc_worst` & `FF+rc_best` | 真实 CTS / RCDB / **SI On + OCV** | `25.39 ns` / **`-15.825 ns`** | **886** | — / **`+0.004 ns`** | **0** | `0.398~0.446 ns` / `48 ps` |
| **4. Post-Route STA（标准）** | PT `SS + rc_worst` (0.9V/125℃) | 真实 CTS / **100% SPEF**（无 SI/OCV） | `10.08 ns` / **`+0.08 ns`** | **0** | `0.73 ns` / **`+0.23 ns`** | **0** | `0.40~0.45 ns` / `50 ps` |
| **4. Post-Route STA（标准）** | PT `FF + rc_best` (1.2V/0℃) | 真实 CTS / **100% SPEF**（无 SI/OCV） | `1.72 ns` / **`+8.20 ns`** | **0** | `0.14 ns` / **`+0.00 ns`** | **0** | `0.08~0.09 ns` / `10 ps` |

### 交叉验证结论
1. **DC 与 Pre-Layout PT 100% 吻合**：SS 角均报告 `9.29 ns / +0.44 ns`。
2. **Pre-Layout Hold 违例已完全修复**：Pre-Layout FF 角的 6,355 条 Hold 违例（`-0.15 ns`）经 Innovus CTS 与 Post-CTS 优化后，在 **Innovus Post-Route（`+0.004 ns`, 0 违例）** 和 **PrimeTime Post-Route（`+0.00 ns`, 0 违例）** 中双双清零收敛。
3. **Innovus 与 PT 时钟树建模高度一致**：Innovus CCOpt 报告的 SS 角时钟树延迟 `0.398~0.446 ns`（Skew `48 ps`）与 PrimeTime 反标 SPEF 后的 `clock_timing.rpt`（`0.40~0.45 ns`，Skew `50 ps`）精确吻合。

---

## 5. 65nm (`SMIC 65nm`) vs 45nm (`gsclib045`) 跨工艺节点对比

| 对比维度 | SMIC 65nm（V1 基线，[asic_backend](../asic_backend/README.md)） | Cadence 45nm（本目录，`gsclib045`） | 变化 / 洞察 |
| --- | --- | --- | --- |
| **完成深度** | DC 逻辑综合 + PT Pre-Layout STA | **完整 RTL → DC → Pre-PT → Innovus P&R → Post-PT → GDSII** | 打通版图、寄生提取与物理签核全闭环 |
| **DC 综合角** | TT（`1.20 V, 25 ℃`） | **SS（`0.90 V, 125 ℃`）** | 45nm 直接按最坏角综合，消除了 65nm V1 的 SS 角 Setup 大幅违例 |
| **DC 综合单元面积** | `105,370.9 µm²`（`0.105 mm²`） | **`81,110.4 µm²`（`0.081 mm²`）** | 工艺微缩带来 **`-23.0%`** 面积缩减（布局布线后为 `94,119.4 µm²`，Die `0.158 mm²`） |
| **DC 标准单元数** | `28,934`（FF `6,355`） | `29,011`（FF `6,355`） | 架构完全一致，寄存器数量严格相等 |
| **BTB / ALU / RegFile 面积占比** | `49.2%` / `28.1%` / `13.7%` | `47.9%` / `28.8%` / `13.7%` | 跨工艺节点下结构占比高度稳定，64 项寄存器阵列 `btb` 仍是最大面积/功耗瓶颈 |
| **Pre-Layout PT SS Setup (100 MHz)** | `-11.10 ns` (VIOLATED，延时 `20.68 ns`) | **`+0.44 ns` (MET，延时 `9.29 ns`)** | 45nm 器件更快 + SS 角定向综合，关键路径缩短 `55.1%` |
| **Pre-Layout PT FF Hold** | `-0.10 ns` (VIOLATED) | `-0.15 ns` (VIOLATED) → **Post-Route 0 违例** | 经 CTS + Post-CTS 修复后全芯片 Hold 收敛 |
| **物理签核与版图** | 未进行 P&R | **0 DRC / 0 LVS 连接性 / 0 Place 违例**，47 MB GDSII | 完成完整物理交付 |

---

## 6. 遗留违例与根因分析（如实记录，不掩盖问题）

虽然 **物理验证（DRC/Connectivity/CheckPlace）** 与 **标准 Post-Route PrimeTime STA（无 SI/OCV）** 均达到 0 违例，但受限于跳过了 Innovus Step 08（`optDesign -postRoute`）以及综合阶段未禁用最小驱动单元，当前版本仍存在两类真实残留违例：

### 6.1 DRV（设计规则）残留违例
- **现象数据**：
  - **Post-Route PrimeTime（SS+`rc_worst`）**：残留 **`max_transition` 违例 `1,114` 处**（库内默认上限 `0.28 ns`，最差节点 `btb/U5483/Y` 与负载端达到 **`1.56 ns`**，Slack `-1.28 ns`）与 **`max_fanout` 违例 `727` 处**（上限 `16`，最差节点 `alu/PRECTS_FE_OFC1838_n1467/Y` 扇出达到 `71`，Slack `-55`）。
  - **Innovus Post-Route（`final_setup.summary.rpt`）**：在 SI On + OCV 悲观分析下，共检出 **`10,542` 条 `max_tran` 违例**（最差 `-1.871 ns`）与 **`727` 条 `max_fanout` 违例**；`max_cap` 与 `max_length` 均为 `0` 违例。
- **根因**：
  1. 我们在 `datapath_innovus.sdc` 中将数据路径 `max_transition` 设为 `0.40 ns`，但 `slow_vdd1v0_basicCells.lib` 库文件自身硬编码了更严格的 `default_max_transition = 0.28 ns`，工具在布线后仍以 `min(0.40, 0.28) = 0.28 ns` 考核；
  2. 为避免 Step 08 在 93.2% 高密度下无限空转（每轮 6 分钟仅改 2 个 Buffer / 4 个 Resize），工程上直接从 `07_route.enc` 进入 Step 09 收尾，未对详细布线后新增的寄生电容执行布线后 DRV 缓冲修复。

### 6.2 Innovus 开启 SI 串扰 + OCV 下的 Setup 违例（`WNS = -15.825 ns`）
- **现象数据**：
  - Innovus `timeDesign -postRoute`（配置为 `MMMC OCV + SI On + postRoute_xcap = 1.22`）报告 **`WNS = -15.825 ns`**、**`TNS = -5,244.7 ns`**，共 **886 条 `reg2reg` 违例路径**（`in2reg = +3.210 ns`、`reg2out = +7.742 ns` 均收敛）。
  - 核查 `timing_setup.rpt` 与 `final_setup.tran.gz`，最差路径为 **`alu/u_fp_mul/g_r_reg` → `alu/u_fp_mul/out_reg_4_`**（Arrival Time = `25.386 ns`，Required Time = `9.561 ns`）。
- **深层物理根因（为什么 PT 无 SI 时 `+0.08 ns`，而 Innovus SI+OCV 时 `-15.825 ns`？）**：
  - 该路径穿过浮点乘法器舍入模块 `alu/u_fp_mul/u_round`，**连续串联了 45 级最小驱动强度 `XL` 标准单元**（大量 `NAND2XL` / `NOR2XL`、`DFFQXL`）；
  - 最小驱动 `XL` 单元等效输出电阻极大，抗容性耦合串扰能力极弱。在 Innovus 开启 **SI 串扰分析（`SI On`）+ `postRoute_xcap = 1.22` + OCV** 后，每级 `XL` 单元的边沿翻转时间被邻近攻击线严重拖慢——例如 `alu/u_fp_mul/u_round/U38/Y`（`NAND2XL`）的下降沿 Slew 恶化至 **`1.013 ns`**（超库上限 `0.280 ns` 达 `-0.733 ns`），导致单级门延时膨胀至 **`0.668~0.728 ns`**；
  - 这种劣化 Slew 沿 45 级串联链**逐级放大累积**，最终使整条路径延时从标准无 SI 下的 `<10 ns` 暴增至 `25.386 ns`，形成 `-15.825 ns` 的 Setup 违例。

### 6.3 后续 V2 闭环改进方案
若需在不修改 RTL 的前提下，将 **DRV（`max_tran` / `max_fanout`）** 与 **Innovus SI + OCV Setup 违例** 全部清零，只需执行三项针对性改动：
1. **全流程禁用最小驱动 `*XL` 单元**：在 DC 综合（`set_dont_use [get_lib_cells */*XL]`）及 Innovus 优化（`setDontUse *XL true`）阶段彻底禁用 `*XL` 单元，强制工具选用 `X1`/`X2`/`X4` 等正常驱动单元，直接斩断 `u_round` 等长链路的串扰 Slew 滚雪球效应；
2. **预留更充裕的物理空间**：将 Floorplan 初始核心利用率由 `60%` 下调至 **`50%`**（增大约 20% 硅片面积），确保布线后 DRV 修复与单元放大（Upsize）时密度保持在 `75%~80%` 以内，不再出现 93% 拥塞锁死；
3. **完整跑通 Step 08（`optDesign -postRoute -setup -hold -drv`）**：在无 `*XL` 单元且空间充裕的前提下，Step 08 可快速收敛 DRV 与 SI+OCV 时序，并在 Step 05 PrimeTime 中同步开启 `set_si_delay_enable` 与 OCV derate 完成最高等级签核。

---

## 7. 目录结构

```text
asic_backend_45nm/
├── README.md                                 # 本全流程总结与签核报告
├── dc/
│   └── report/                               # 45nm Synopsys DC SS 角核心报告（qor / area / pwr / constraint / resource / link）
├── pt_pre/
│   └── report/
│       ├── ss_0p9v_125c/                     # 45nm Pre-Layout PT SS 角报告（qor / check_timing / clock_summary / analysis_coverage）
│       └── ff_1p2v_0c/                       # 45nm Pre-Layout PT FF 角报告
├── innovus/
│   ├── scripts/                              # Innovus 17.14 全流程 Tcl 脚本（run_all / run_step09 / viewDefinition）
│   └── 09_chipfinish/                        # 最终物理验证与 PPA 报告（verify_drc / verifyConnectivity / checkPlace / gate_count / area / power / setup & hold summary）
└── pt_post/
    └── report/
        ├── ss_0p9v_125c_rcworst/             # 45nm Post-Route PT SS + rc_worst SPEF 签核报告
        └── ff_1p2v_0c_rcbest/                # 45nm Post-Route PT FF + rc_best SPEF 签核报告
```

> **说明**：为遵守工艺库许可规范与保持仓库轻量，商业/教学工艺库（`.lib`/`.db`/`.lef`）以及大体积物理二进制/冗长明细文件（47 MB `datapath.gds`、5 MB `datapath.def.gz`、两份 7.7 MB `.spef.gz`、Innovus `.enc.dat` 数据库等）不纳入 Git 仓库，保留于服务器工作区；本目录仅包含全流程 Tcl 脚本与核心签核文本报告。
