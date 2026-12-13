"""指令编码与 RV32 参考运算。"""
import operator
import fp_reference

MASK = 0xffffffff
R = dict(ADD=(0, 0), SUB=(0, 32), SLL=(1, 0), SLT=(2, 0), SLTU=(3, 0),
         XOR=(4, 0), SRL=(5, 0), SRA=(5, 32), OR=(6, 0), AND=(7, 0),
         MUL=(0, 1), MULH=(1, 1), MULHSU=(2, 1), MULHU=(3, 1),
         DIV=(4, 1), DIVU=(5, 1), REM=(6, 1), REMU=(7, 1))
I = dict(ADDI=0, SLLI=1, SLTI=2, SLTIU=3, XORI=4, SRLI=5, SRAI=5, ORI=6, ANDI=7)
LOAD = dict(LB=0, LH=1, LW=2, LBU=4, LHU=5)
STORE = dict(SB=0, SH=1, SW=2)
BRANCH = dict(BEQ=0, BNE=1, BLT=4, BGE=5, BLTU=6, BGEU=7)
INTEGER = [*R, *I, *LOAD, *STORE, *BRANCH, 'LUI', 'AUIPC', 'JAL', 'JALR']
OPS = [*INTEGER, *fp_reference.FUNCT7]
DIVISION = ('DIV', 'DIVU', 'REM', 'REMU')


def signed(v, bits=32):
    sign = 1 << (bits - 1)
    return ((v & (2 * sign - 1)) ^ sign) - sign


def imm_word(opcode, rd, f3, rs1, imm):
    return (imm & 4095) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | opcode


def split_offset(imm, branch):
    if branch:
        return ((imm >> 12 & 1) << 31 | (imm >> 5 & 63) << 25 |
                (imm >> 1 & 15) << 8 | (imm >> 11 & 1) << 7)
    return (imm >> 5 & 127) << 25 | (imm & 31) << 7


def jump_word(rd, offset):
    return ((offset >> 20 & 1) << 31 | (offset >> 1 & 1023) << 21 |
            (offset >> 11 & 1) << 20 | (offset >> 12 & 255) << 12 | rd << 7 | 0x6f)


def arithmetic(op, a, b):
    sa, sb = signed(a), signed(b)
    simple = {'ADD': operator.add, 'SUB': operator.sub, 'AND': operator.and_,
              'OR': operator.or_, 'XOR': operator.xor, 'SLTU': operator.lt}
    if op in simple:
        return simple[op](a, b)
    if op == 'SLT': return sa < sb
    if op == 'SLL': return a << (b & 31)
    if op == 'SRL': return a >> (b & 31)
    if op == 'SRA': return sa >> (b & 31)
    if op == 'MUL': return a * b
    if op == 'MULH': return (sa * sb) >> 32
    if op == 'MULHSU': return (sa * b) >> 32
    if op == 'MULHU': return (a * b) >> 32
    if op in DIVISION:
        if not b: return a if op.startswith('REM') else MASK
        if op == 'DIVU': return a // b
        if op == 'REMU': return a % b
        # 有符号除法向零取整，Python 的 // 对负数向下取整。
        q = abs(sa) // abs(sb)
        if (sa < 0) != (sb < 0): q = -q
        return q if op == 'DIV' else sa - q * sb
    raise ValueError(op)
