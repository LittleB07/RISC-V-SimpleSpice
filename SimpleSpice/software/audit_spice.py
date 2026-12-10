"""Audit every little-endian IMEM word, including funct7 and shift encodings."""
import argparse
from collections import Counter
from pathlib import Path
import struct

# Key masks include all fixed encoding bits. Register/immediate bits stay free.
def patterns():
    table = []
    def group(opcode, names, funct7=None):
        for f3, name in enumerate(names.split()):
            if name != "-":
                mask = 0x707f if funct7 is None else 0xfe00707f
                value = opcode | (f3 << 12) | ((funct7 or 0) << 25)
                table.append((mask, value, name))
    group(0x33, "add sll slt sltu xor srl or and", 0)
    group(0x33, "sub - - - - sra", 32)
    group(0x33, "mul mulh mulhsu mulhu div divu rem remu", 1)
    group(0x13, "addi - slti sltiu xori - ori andi")
    group(0x13, "- slli - - - srli", 0)
    group(0x13, "- - - - - srai", 32)
    group(0x03, "lb lh lw - lbu lhu")
    group(0x23, "sb sh sw")
    group(0x63, "beq bne - - blt bge bltu bgeu")
    group(0x67, "jalr")
    table.extend((0x7f, op, name) for op, name in
                 [(0x37, "lui"), (0x17, "auipc"), (0x6f, "jal")])
    for f7, name in enumerate(("fadd.s", "fsub.s", "fmul.s", "fdiv.s")):
        group(0x53, name, f7 * 4)
    assert len(table) == 49
    return table

def audit(words):
    if not 1 <= len(words) <= 1024:
        raise ValueError("Image must contain 1..1024 words")
    counts = Counter()
    allowed = patterns()
    for pc, word in enumerate(words):
        for mask, value, name in allowed:
            if word & mask == value:
                counts[name] += 1
                break
        else:
            raise ValueError(f"Illegal instruction at PC 0x{pc*4:04x}: {word:08x}")
    return counts

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("binary", type=Path)
    parser.add_argument("image", type=Path)
    args = parser.parse_args()
    words = [w for w, in struct.iter_unpack("<I", args.binary.read_bytes())]
    counts = audit(words)
    print(f"{len(words)} words, {len(words)*4} bytes, {len(counts)}/49 instruction types")
    print(" ".join(f"{k}={v}" for k,v in sorted(counts.items())))
    args.image.write_text("".join(f"{w:08x}\n" for w in words), encoding="ascii")
