"""按项目的单精度舍入和次正规数规则，计算写回寄存器的 32 位数据。"""

FUNCT7 = {'FADD.S': 0x00, 'FSUB.S': 0x04, 'FMUL.S': 0x08, 'FDIV.S': 0x0c}


def instruction(op, rd, rs1, rs2, rm):
    return FUNCT7[op] << 25 | rs2 << 20 | rs1 << 15 | rm << 12 | rd << 7 | 0x53


def flush_subnormal(bits):
    if bits & 0x7f800000 == 0:
        return bits & 0x80000000
    return bits


def evaluate(op, a, b):
    import numpy as np

    # 用单精度运算直接舍入。输入和输出的次正规数按项目约定保留符号并置零。
    x = np.uint32(flush_subnormal(a)).view(np.float32)
    y = np.uint32(flush_subnormal(b)).view(np.float32)
    calc = {'FADD.S': np.add, 'FSUB.S': np.subtract,
            'FMUL.S': np.multiply, 'FDIV.S': np.divide}[op]
    with np.errstate(all='ignore'):
        value = calc(x, y, dtype=np.float32)
    if np.isnan(value):
        return 0x7fc00000
    return flush_subnormal(int(value.view(np.uint32)))


def operands(rng):
    # 交叉组合符号、零、无穷、NaN、次正规数以及正规数范围的两端。
    special = (0, 0x80000000, 0x3f800000, 0xbf800000, 0x00800000,
               0x7f7fffff, 0x00000001, 0x807fffff, 0x7f800000, 0xff800000,
               0x7fc01234, 0x7f800001)
    pairs = [(0x3fc00000, 0x40000000),    # 1.5 和 2.0
             (0x3f800000, 0x33800000),    # 1.0 和半个末位单位
             (0x3f800001, 0x33800000),    # 相邻的奇数尾数
             (0x3f800001, 0xbf800000),    # 几乎完全抵消
             (0x3f800000, 0x40400000),    # 1.0 和 3.0
             (0x00800000, 0x3f000000)]    # 最小正规数和 0.5
    pairs.extend((a, b) for a in special for b in special)
    # 最小正规数的两侧，以及乘数最接近 1 的三个取值。
    for sign in (0, 0x80000000):
        for magnitude in (0x007fffff, 0x00800000, 0x00800001):
            for factor in (0x3f7fffff, 0x3f800000, 0x3f800001):
                pairs.append((sign | magnitude, factor))
    # 控制指数差，覆盖加减法的抵消、半末位附近的舍入和大数加小数。
    for delta in (0, 1, 2, 3, 22, 23, 24, 25):
        for _ in range(4):
            exp = rng.randrange(26, 254)
            a = exp << 23 | rng.getrandbits(23)
            b = (exp - delta) << 23 | rng.getrandbits(23) | rng.getrandbits(1) << 31
            pairs.append((a, b))
    pairs.extend((rng.getrandbits(32), rng.getrandbits(32)) for _ in range(64))
    return pairs
