"""为 UVM 生成机器指令和预期写回记录。所有数值按 RV32 的 32 位规则处理。"""
import argparse
import operator
import random
from pathlib import Path
import fp_reference

MASK = 0xffffffff
BASE = 0x100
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


def make_case(op, n, a, b, initial):
    rd = (3, 9, 1, 3)[n % 4] if n != 8 else 0
    writes = []
    rom = []
    mem_kind = addr = lane_mask = 0
    final_mem = initial
    next_pc = 32
    result = None
    if op in fp_reference.FUNCT7:
        # rm=000 直接选最近偶数，rm=111 在本项目中也使用最近偶数。
        target = fp_reference.instruction(op, rd, 1, 2, 7 if n % 2 else 0)
        result = fp_reference.evaluate(op, a, b)
    elif op in R:
        f3, f7 = R[op]
        target = f7 << 25 | 2 << 20 | 1 << 15 | f3 << 12 | rd << 7 | 0x33
        result = arithmetic(op, a, b)
    elif op in I:
        imm = signed(b, 12)
        if op in ('SLLI', 'SRLI', 'SRAI'):
            imm = b & 31
        coded = imm | 0x400 if op == 'SRAI' else imm
        target = imm_word(0x13, rd, I[op], 1, coded)
        result = arithmetic('SLTU' if op == 'SLTIU' else op[:-1], a, imm & MASK)
    elif op in ('LUI', 'AUIPC'):
        upper = a & 0xfffff000
        target = upper | rd << 7 | (0x37 if op == 'LUI' else 0x17)
        result = upper + (28 if op == 'AUIPC' else 0)
    elif op in LOAD or op in STORE:
        size = {'B': 1, 'H': 2, 'W': 4}[op[1]]
        offset = (n % (4 // size)) * size
        addr = BASE + offset
        imm = (-4, 8, 0)[n % 3]
        a = addr - imm
        bits = size * 8
        mask = (1 << bits) - 1
        if op in LOAD:
            mem_kind = 1
            target = imm_word(3, rd, LOAD[op], 1, imm)
            value = initial >> (offset * 8) & mask
            result = value if op.endswith('U') else signed(value, bits)
        else:
            mem_kind = 2
            target = split_offset(imm, False) | 2 << 20 | 1 << 15 | STORE[op] << 12 | 0x23
            lane_mask = ((1 << size) - 1) << offset
            shifted = mask << (8 * offset)
            final_mem = (initial & ~shifted) | ((b & mask) << (8 * offset))
    elif op in BRANCH:
        dest = (20, 36, 40)[n % 3]
        take = {'BEQ': a == b, 'BNE': a != b, 'BLT': signed(a) < signed(b),
                'BGE': signed(a) >= signed(b), 'BLTU': a < b, 'BGEU': a >= b}[op]
        next_pc = dest if take else 32
        target = split_offset(dest-28, True) | 2 << 20 | 1 << 15 | BRANCH[op] << 12 | 0x63
    else:
        next_pc = (20, 36, 40)[n % 3]
        result = 32
        if op == 'JAL':
            target = jump_word(rd, next_pc-28)
        else:
            imm = (-5, 7, 0)[n % 3]
            a = next_pc + (n % 2) - imm
            target = imm_word(0x67, rd, 0, 1, imm)

    # 用两条真实指令装入每个操作数，记录程序应产生的每次非零寄存器写回。
    for reg, val in [(1, a), (2, b)]:
        upper = (val + 0x800) & 0xfffff000
        writes.append((4*len(rom), reg, upper))
        rom.append(upper | reg << 7 | 0x37)
        writes.append((4*len(rom), reg, val))
        rom.append(imm_word(0x13, reg, 0, reg, val))
    rom += [jump_word(0, 12), imm_word(0x13, 6, 0, 0, 6), jump_word(0, 16), target,
            imm_word(0x13, 4, 0, 0, 4), imm_word(0x13, 7, 0, 0, 7),
            imm_word(0x13, 5, 0, 0, 5), jump_word(0, 0)]
    if result is not None and rd:
        writes.append((28, rd, result & MASK))
    if op in fp_reference.FUNCT7:
        # 下一条指令立即读取浮点结果；交替测试整数读取和连续两条同类浮点指令。
        operand = result if rd else 0
        if n % 2:
            rom[8] = fp_reference.instruction(op, 4, rd, 2, 0)
            forwarded = fp_reference.evaluate(op, operand, b)
        else:
            rom[8] = imm_word(0x13, 4, 0, rd, 0)
            forwarded = operand
        rom[9] = imm_word(0x13, 7, 0, 4, 0)
        writes.extend([(32, 4, forwarded), (36, 7, forwarded)])
    else:
        for pc, reg in {20: [(20, 6)], 32: [(32, 4), (36, 7)], 36: [(36, 7)], 40: []}[next_pc]:
            writes.append((pc, reg, reg))
    writes.append((40, 5, 5))
    fields = [n, a, b, initial, final_mem, mem_kind, addr, lane_mask, len(writes)]
    fields += rom + [v for event in writes for v in event]
    return op + ' ' + ' '.join(f'{v & MASK:08x}' for v in fields)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('selection')
    parser.add_argument('output', type=Path)
    parser.add_argument('--seed', type=int, default=20261204)
    args = parser.parse_args()
    groups = {'supported': OPS, 'division': DIVISION, 'all': OPS,
              'integer': INTEGER, 'float': fp_reference.FUNCT7}
    selected = groups.get(args.selection, [args.selection.upper()])
    edge = [(7, 5), (-7, 3), (0, 0), (1, 1), (0x80000000, -1), (-1, 31),
            (0x7fffffff, 1), (-1, 0), (0xaaaaaaaa, 0x55555555), (1, -2048),
            (0x80000000, 2047), (0x80000000, 32), (7, -3)]
    lines = []
    for op in selected:
        if op not in OPS: parser.error(f'Unknown instruction {op}')
        rng = random.Random(args.seed + OPS.index(op))
        if op in fp_reference.FUNCT7:
            pairs = fp_reference.operands(rng)
        else:
            pairs = edge + [(rng.getrandbits(32), rng.getrandbits(32)) for _ in range(12)]
        for n, (a, b) in enumerate(pairs):
            initial = 0x80ff7f01 if n < 4 else rng.getrandbits(32)
            lines.append(make_case(op, n, a & MASK, b & MASK, initial))
    args.output.write_text(str(len(lines))+'\n'+'\n'.join(lines)+'\n', encoding='ascii')
    print(f'{len(selected)} instruction types, {len(lines)} cases, seed={args.seed}')


if __name__ == '__main__':
    main()
