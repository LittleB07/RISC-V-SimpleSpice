# RISC-V 单精度浮点单元（FPU）精简设计讲义

> **目标**：在 `RISC-V-SimpleSpice` 上手写 **IEEE 754 binary32** 加、减、乘、除单元。采用 **RNE（最近偶数）舍入**，次正规数暂按 **0** 处理（DAZ/FTZ，足以覆盖电路分析数值范围）。

---

## 一、前置知识

### 1.1 IEEE 754 单精度（32 位）编码

```text
31  |  30       23  |  22                    0
 S  |     E (8b)    |         F (23b)
符号 |  移码(+127)   |       小数部分
```

| 类别 | `E` | `F` | 数值 | 硬件解包 |
| :--- | :---: | :---: | :--- | :--- |
| 零 | `0` | `0` | $(-1)^S \cdot 0$ | 特殊值（`+0` / `-0` 均合法） |
| 次正规数 | `0` | $\ne 0$ | $(-1)^S \cdot (0.F)_2 \cdot 2^{-126}$ | 本方案按 `0` 处理 |
| 正规数 | `1~254` | 任意 | $(-1)^S \cdot (1.F)_2 \cdot 2^{E-127}$ | **24 位尾数** `M = {1'b1, F}` $\in [1, 2)$ |
| 无穷大 | `255` | `0` | $(-1)^S \cdot \infty$ | 特殊值 |
| NaN | `255` | $\ne 0$ | 非数 | 统一输出 `32'h7fc0_0000` |

> **性质**：移码使正数的 `{E, F}` 可直接按 31 位无符号整数比大小。

### 1.2 四则运算统一流程

所有浮点运算都走四步：**拆包 `(S, E, M)` $\rightarrow$ 阶码与尾数运算 $\rightarrow$ 规格化回 $[1, 2)$ $\rightarrow$ 舍入打包**。

| 运算 | 符号 $S$ | 阶码公式 | 尾数操作 | 规格化方式 | 难度 |
| :--- | :---: | :---: | :--- | :--- | :---: |
| **乘 `FMUL`** | $S_a \oplus S_b$ | $E_a + E_b - 127$ | $M_a \times M_b \in [1,4)$ | 右移 0 或 1 位 | 低（先写） |
| **除 `FDIV`** | $S_a \oplus S_b$ | $E_a - E_b + 127$ | 预对齐后逐位恢复余数 | 无需移位 | 中 |
| **加减 `FADD/SUB`** | 绝对值大者 | $\max(E_a, E_b)$ | 先对阶右移，同号加/异号减 | 右移 1 位或 LZC 左移 | 高 |

### 1.3 舍入（RNE 与 G / R / S）

在 24 位尾数最低位 `M[0]`（1 ULP）后保留保护位：

```text
M[23] ... M[0] |   G       R        S
--- 24位尾数 --- | 2^-24   2^-25   更低位按位或
```

- **规格化前**（`fp_addsub` 内部）：必须保留 **`G, R, S` 三位**——因为减法借位需左移 1 位，原 `R` 会变成新的 `G`，提前把 `R` 合并进 `S` 会丢失这一位。
- **规格化后**（进 `fp_round_pack`）：不再移位，`R` 和 `S` 可合并为 1 个粘滞位 `s_in`，RNE 进位公式仅 1 行：
  ```verilog
  wire round_up = g_in && (s_in | mant_in[0]); // >0.5进1；=0.5时奇进偶不进；<0.5舍去
  ```
- **二次规格化**：若 `mant == 24'hFF_FFFF` 且 `round_up == 1`，加 1 溢成 25 位，需小数清零并**阶码 `+1`**。

---

## 二、四个核心模块设计

> **统一命名与位宽**：`mant` = 24 位带隐藏位尾数；`frac` = 23 位小数；`exp` = **10 位有符号阶码 `signed [9:0]`**（防 8 位运算回绕，直接用 `>= 10'sd255` 判上溢、`<= 10'sd0` 判下溢）。

### 2.1 公共舍入打包：`fp_round_pack`（组合逻辑）

```verilog
module fp_round_pack (
    input  wire              sign_in,
    input  wire signed [9:0] exp_in,
    input  wire       [23:0] mant_in,
    input  wire              g_in, s_in,
    output reg        [31:0] fp_out
);
```

1. `round_up = g_in && (s_in | mant_in[0])`
2. `mant_round[24:0] = {1'b0, mant_in} + {24'd0, round_up}`（25 位，防全 1 进位丢失）
3. 若 `mant_round[24] == 1`：`exp_final = exp_in + 10'sd1`，`frac_final = 23'd0`；否则 `exp_final = exp_in`，`frac_final = mant_round[22:0]`
4. 打包输出：
   - `exp_final >= 10'sd255` $\rightarrow$ `{sign_in, 8'hFF, 23'd0}`（`±Inf`）
   - `exp_final <= 10'sd0` $\rightarrow$ `{sign_in, 31'd0}`（`±0`）
   - 其余 $\rightarrow$ `{sign_in, exp_final[7:0], frac_final}`

---

### 2.2 浮点乘法：`fp_mul`（3 拍，推荐先写）

- **拍 1（锁存 + 拆乘法）**：适配 Artix-7 DSP48E1（24×17 无符号），把 `mb` 按 17 位拆成两块：
  - `p_lo[40:0] = ma * mb[16:0]`，`p_hi[30:0] = ma * mb[23:17]`
- **拍 2（合并 + 规格化）**：`prod[47:0] = {7'd0, p_lo} + {p_hi, 17'd0}`（`Q2.46`，`prod[47:46]` 为整数位）
  | 条件 | `mant[23:0]` | `g_in` | `s_in` | `exp_norm` |
  | :--- | :--- | :--- | :--- | :--- |
  | `prod[47] == 1` | `prod[47:24]` | `prod[23]` | `|prod[22:0]` | `exp_sum + 10'sd1` |
  | `prod[47] == 0` | `prod[46:23]` | `prod[22]` | `|prod[21:0]` | `exp_sum` |
- **拍 3**：送入 `fp_round_pack`，叠加特殊值选择，拉高 `done` 1 拍。
- **特殊值（按顺序）**：任一 `NaN` $\rightarrow$ `qNaN`；`0 × Inf` $\rightarrow$ `qNaN`；任一 `Inf` $\rightarrow$ `±Inf`；任一 `0` $\rightarrow$ `±0`。

---

### 2.3 浮点除法：`fp_div`（26 拍，同队友 `divider.v` 思路）

- **预对齐（启动拍 `IDLE -> RUN`）**：保证商恒在 $[1, 2)$，首位商 `q[24]` 必为 `1`：
  - 若 `ma < mb`：`rem_init[24:0] = {ma, 1'b0}`，`exp_base = exp_diff - 10'sd1`
  - 若 `ma >= mb`：`rem_init[24:0] = {1'b0, ma}`，`exp_base = exp_diff`
  - 锁存初值：`rem[23:0] <= rem_init - {1'b0, mb}`，`q[24:0] <= 25'd1`，`mb_reg <= mb`，`cnt <= 5'd23`。
- **迭代拍（`RUN`，24 拍）**：每拍落一个 `0` 试减，算出 1 位商：
  ```verilog
  wire [24:0] trial    = {rem, 1'b0};
  wire        q_bit    = (trial >= {1'b0, mb_reg});
  wire [23:0] rem_next = q_bit ? (trial - {1'b0, mb_reg}) : trial[23:0];
  ```
  上升沿：`rem <= rem_next`，`q <= {q[23:0], q_bit}`，`cnt == 0` 转 `ROUND`。
- **舍入拍（`ROUND -> IDLE`）**：`mant = q[24:1]`，`g_in = q[0]`，`s_in = (rem != 24'd0)`（余数非零说明未除尽），送 `fp_round_pack` 并拉高 `done` 1 拍。
- **特殊值（按顺序）**：任一 `NaN` $\rightarrow$ `qNaN`；`0/0` 或 `Inf/Inf` $\rightarrow$ `qNaN`；`a=Inf` 或 `b=0` $\rightarrow$ `±Inf`；`a=0` 或 `b=Inf` $\rightarrow$ `±0`。

---

### 2.4 浮点加减：`fp_addsub`（3 拍）

先做 `sb_eff = b[31] ^ is_sub`，将减法统一为 $A + B_{\text{eff}}$：

- **拍 1（拆包 + 交换 + 对阶）**：
  1. 比较 `{ea, fa}` 与 `{eb, fb}`，交换使 `big >= sml`（保证 `exp_diff >= 0`、相减非负，`eff_sub = s_big ^ s_sml`）。
  2. 50 位移位提取 `{G, R, S}`（右端拼 26 位缓冲槽接住所有移出位）：
     ```verilog
     wire [4:0]  shift_amt = (exp_diff > 8'd26) ? 5'd26 : exp_diff[4:0];
     wire [49:0] shifted   = {m_sml, 26'd0} >> shift_amt;
     wire [26:0] m_sml_ext = {shifted[49:24], |shifted[23:0]}; // {M[23:0], G, R, S}
     wire [26:0] m_big_ext = {m_big, 3'b000};
     ```
- **拍 2（加减 + 前导零计数 LZC）**：
  1. `sum[27:0] = eff_sub ? ({1'b0, m_big_ext} - {1'b0, m_sml_ext}) : ({1'b0, m_big_ext} + {1'b0, m_sml_ext})`
  2. 用 27 行 `casez` 优先编码器统计 `sum[26:0]` 前导零个数 `lz`（`1 ~ 26`）。
- **拍 3（规格化 + 舍入打包）**：按 `sum[27:26]` 分 4 种情况送 `fp_round_pack` 并拉高 `done` 1 拍：
  - `sum == 0`：直接输出 `32'h0000_0000`（`+0`）；
  - `sum[27] == 1`（进位）：`mant = sum[27:4]`，`g_in = sum[3]`，`s_in = |sum[2:0]`，`exp_norm = e_big + 1`；
  - `sum[27:26] == 2'b01`（不变）：`mant = sum[26:3]`，`g_in = sum[2]`，`s_in = sum[1] | sum[0]`，`exp_norm = e_big`；
  - `sum[27:26] == 2'b00`（左移）：`norm_left = {sum[26:1], 1'b0} << lz`，`mant = norm_left[26:3]`，`g_in = norm_left[2]`，`s_in = sum[0]`（保留粘滞位），`exp_norm = e_big - lz`。
- **特殊值（按顺序）**：任一 `NaN` $\rightarrow$ `qNaN`；异号 `Inf` 相加 $\rightarrow$ `qNaN`；任一 `Inf` $\rightarrow$ 该 `Inf`；均为 `0` $\rightarrow$ `{(sa & sb_eff), 31'd0}`；其一为 `0` $\rightarrow$ 另一数。

---

## 三、RISC-V 指令规范与 CPU 接入

### 3.1 `OP-FP` 指令编码（全部为 R-type，`opcode = 7'b1010011`）

```text
31    27 | 26  25 | 24   20 | 19   15 | 14    12 | 11   7 | 6       0
 funct5  |  fmt   |   rs2   |   rs1   | rm/func3 |   rd   | 1010011
|<---- func7 ---->|    (fmt = 2'b00 表示单精度 .S)
```

| 类别 | 指令 | `func7` (`[31:25]`) | `func3` (`[14:12]`) | 备注 |
| :--- | :--- | :---: | :---: | :--- |
| **核心四则** | `FADD.S` / `FSUB.S` / `FMUL.S` / `FDIV.S` | `0x00` / `0x04` / `0x08` / `0x0C` | `rm` | GCC 常发 `rm=3'b111(DYN)`，译码视为默认 RNE |
| 符号操作 *(选做)* | `FSGNJ.S` / `FSGNJN.S` / `FSGNJX.S` | `0x10` | `000` / `001` / `010` | 拷贝 / 取负 `-x` / 绝对值 `|x|`（3 行组合逻辑） |
| 浮点比较 *(选做)* | `FLE.S` / `FLT.S` / `FEQ.S` | `0x50` | `000` / `001` / `010` | `+0 == -0` 为真，含 `NaN` 恒为 `0` |
| 整浮转换 *(选做)* | `FCVT.W.S` / `FCVT.S.W` | `0x60` / `0x68` | `rm` | `rs2=5'b00000`（有符号），`5'b00001`（无符号） |

### 3.2 接入队友 CPU（推荐 Zfinx：复用 `x0~x31` 寄存器）

`Zfinx` 与 `RV32F` 的上述机器码完全相同，但直接用 `x0~x31` 和现有 `LW/SW`，**无需新建浮点寄存器堆和前递逻辑**。编译用 `-march=rv32im_zfinx -mabi=ilp32`（旧工具链可用内联汇编 `.insn r 0x53, 0, 0x00, %0, %1, %2`）。

**源码 4 处改动**（多周期冻结细节见 [流水线多周期执行原理.md](流水线多周期执行原理.md)）：
1. **`control_unit.v`**：`case(op)` 加 `7'b1010011`（`regwrite = 1`），用剩余的 `ALUcontrol` 编码（`5'b10010` 起）映射上述指令。
2. **新建 `fpu_top.v`**：复用 `divider.v` 握手：`fp_start = fp_en && !fp_busy && !fp_done`，`fpwaitE = fp_en && !fp_done`。
3. **`hazard.v`**：把 `fpwaitE` 并入 `stallF`、`stallD`、`stallE`。
4. **`datapath.v`**：把 `fpwaitE` 并入 `regwriteEM`/`memwriteEM` 的屏蔽条件，并将 `fp_result` 接入 `ALUresultE`。

> **两条铁律**：① 必须在 `fp_start` 第 1 拍锁存 `srcAE / srcBE`（防前递数据 2 拍后失效）；② `fp_done` 只能高电平 1 拍（防背靠背浮点指令误放行）。

---

## 四、动手顺序与独立验证

**开发顺序**：`fp_round_pack` $\rightarrow$ `fp_mul` $\rightarrow$ `fp_div` $\rightarrow$ `fp_addsub` $\rightarrow$ `fpu_top` 接入 CPU。每个子模块先单独用 Testbench 跑通，再进 CPU。

**Python 黄金参考**（生成 `.hex` 供 Verilog `$readmemh` 逐比特比对）：
```python
import struct
f2u = lambda x: struct.unpack('>I', struct.pack('>f', x))[0]
u2f = lambda u: struct.unpack('>f', struct.pack('>I', u & 0xFFFFFFFF))[0]
```

**核心必测边界**：

| 测试点 | 输入（16 进制） | 期望输出 |
| :--- | :--- | :--- |
| 符号零 / 抵消 | `0x80000000 + 0x80000000` / `0x3f800000 + 0xbf800000` | `0x80000000` / `0x00000000` |
| RNE 偶不进 / 奇进 | `0x3f800000 + 0x33800000` / `0x3f800001 + 0x33800000` | `0x3f800000` / `0x3f800002` |
| 减法左移 G/R/S | `0x3f800000 - 0x33400000` / `0x3f800000 - 0x32800000` | `0x3f7fffff` / `0x3f800000` |
| LZC 大抵消 | `0x3f800001 - 0x3f800000` | `0x34000000` ($2^{-23}$) |
| 舍入溢阶 / 上溢 | `0x3f7fffff + 0x33000000` / `0x7f7fffff * 0x3f800001` | `0x3f800000` / `0x7f800000` |
| 除法循环小数 | `0x3f800000 / 0x40400000` ($1/3$) | `0x3eaaaaab` |
| 特殊值 | `+Inf+(-Inf)`、`0*Inf`、`0/0`、`1.0/(-0.0)` | 前三 `0x7fc00000`，后 `0xff800000` |
