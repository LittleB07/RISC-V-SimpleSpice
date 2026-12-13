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
