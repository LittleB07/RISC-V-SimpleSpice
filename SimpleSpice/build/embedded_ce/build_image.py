"""Build the parameter-embedded firmware from the sibling application sources."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
APP = HERE.parents[1]
SRC = APP / "software"
sys.path.insert(0, str(APP / "webapp"))
from engine import FIELDS, pack_inputs


def tool_bin():
    if os.environ.get("RISCV_TOOL_BIN"):
        return Path(os.environ["RISCV_TOOL_BIN"])
    path = shutil.which("riscv-none-elf-gcc")
    if path:
        return Path(path).parent
    return APP.parents[1] / ".tools/simple-spice/xpack-riscv-none-elf-gcc-15.2.0-1/bin"


def run(args):
    result = subprocess.run(args, cwd=HERE, capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(result.stdout + result.stderr)
    return result.stdout


def replace_once(src, original, replacement):
    if src.count(original) != 1:
        raise ValueError(f"Firmware source changed near {original!r}")
    return src.replace(original, replacement)


def build():
    params = json.loads((HERE / "params.json").read_text())
    _, words = pack_inputs(params)
    names = ["topology", "bypass_ce", *FIELDS]
    header = ["#pragma once"]
    for name, word in zip(names, words):
        header.append(f"#define PARAM_{name} 0x{word}u")
    header.extend(["", "static inline fp image_operand(fp value) {",
                   '    __asm__ volatile ("" : "+r"(value));',
                   "    return value;", "}"])
    (HERE / "params_gen.h").write_text("\n".join(header) + "\n", encoding="ascii")

    source = (SRC / "simple_spice.c").read_text(encoding="utf-8")
    source = replace_once(source, '#include "spice_abi.h"',
                          '#include "spice_abi.h"\n#include "params_gen.h"')
    source = replace_once(source, "const volatile Inputs *p, fp rb", "fp rb")
    source = replace_once(source, "small_signal(p, rb, ic, ie)", "small_signal(rb, ic, ie)")
    source = replace_once(source, "    const volatile Inputs *p = INPUT;\n", "")

    def operand(match):
        field = match.group(1)
        if field == "nonce":
            return "INPUT->nonce"
        if field not in names:
            raise ValueError(f"Unexpected operand {field}")
        return f"image_operand(PARAM_{field})" if field in FIELDS else f"PARAM_{field}"

    source = re.sub(r"\bp->(\w+)", operand, source)
    (HERE / "simple_spice.c").write_text(source, encoding="utf-8")
    fp_header = (SRC / "fp_zfinx.h").read_text(encoding="utf-8")
    fp_header = replace_once(fp_header, "__asm__(", "__asm__ volatile(")
    (HERE / "fp_zfinx.h").write_text(fp_header, encoding="utf-8")
    for name in ("spice_abi.h", "startup.S", "simple_spice.ld"):
        shutil.copyfile(SRC / name, HERE / name)

    def tool(name, *args):
        return run([tool_bin() / f"riscv-none-elf-{name}.exe", *args])

    flags = ["-march=rv32im", "-mabi=ilp32", "-Os", "-ffreestanding",
             "-fno-builtin", "-msmall-data-limit=0", "-fno-pic", "-fno-stack-protector"]
    tool("gcc", *flags, "-S", "simple_spice.c", "-o", "simple_spice.s")
    tool("gcc", *flags, "-nostdlib", "-Wl,--no-relax,--build-id=none", "-Tsimple_spice.ld",
         "startup.S", "simple_spice.s", "-o", "simple_spice.elf")
    if tool("nm", "-u", "simple_spice.elf").strip():
        raise RuntimeError("ELF contains unresolved symbols")
    dis = tool("objdump", "-d", "-M", "no-aliases,numeric", "simple_spice.elf")
    (HERE / "simple_spice.dis").write_text(dis, encoding="ascii")
    tool("objcopy", "-O", "binary", "simple_spice.elf", "simple_spice.bin")
    audit = run([sys.executable, "-B", SRC / "audit_spice.py", "simple_spice.bin",
                 "simple_spice_riscvtest.txt"])
    audit += tool("objdump", "-h", "simple_spice.elf") + tool("gcc", "--version")
    (HERE / "audit.txt").write_text(audit, encoding="utf-8")
    print(audit)


if __name__ == "__main__":
    build()
