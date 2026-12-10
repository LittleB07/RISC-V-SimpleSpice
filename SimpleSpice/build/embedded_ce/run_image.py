"""Load the compiled image on the application CPU in XSim and save raw evidence."""
import hashlib
import json
import math
from pathlib import Path
import re
import secrets
import shutil
import struct
import sys

HERE = Path(__file__).resolve().parent
APP = HERE.parents[1]
sys.path.insert(0, str(APP / "webapp"))
import engine
from reference import AC, DC, STATES, reference


def run_case(name, image, dmem, nonce, reference_input):
    engine.IMAGE = image
    engine.WORK = HERE / "xsim" / image.parent.name
    _, words = engine.pack_inputs(dmem)
    cycles, output, count, _, snapshot = engine.execute(words, nonce)
    dest = HERE / "runs" / name
    dest.mkdir(parents=True, exist_ok=True)
    for filename in ("spice.log", "spice_input.hex", "spice_output.txt", "nonce.hex", "signature.hex"):
        shutil.copyfile(engine.WORK / filename, dest / filename)
    log = (dest / "spice.log").read_text(errors="replace")
    match = re.search(r"IMAGE_TRACE params=(\d+) nonce=(\d+) add=(\d+) sub=(\d+) mul=(\d+) div=(\d+)", log)
    if not match:
        raise ValueError(f"Missing memory and FPU trace in {dest}")
    trace = dict(zip(("parameter_reads", "nonce_reads", "fadd", "fsub", "fmul", "fdiv"), map(int, match.groups())))
    expected_status, values = reference(engine.pack_inputs(reference_input)[0])
    status = STATES[int(output[0], 16)]
    checks = {}
    for field, word in zip(DC + AC, output[1:18]):
        expected = values[field]
        actual = struct.unpack(">f", bytes.fromhex(word))[0]
        if expected is None:
            matches = word.lower() == "7fc00000"
        else:
            matches = math.isclose(expected, actual, rel_tol=1e-4, abs_tol=0)
        checks[field] = dict(expected=expected, measured=actual if math.isfinite(actual) else str(actual),
                             raw=word, passed=matches)
    record = dict(case=name, image=image.name, image_sha256=hashlib.sha256(image.read_bytes()).hexdigest(),
                  snapshot=snapshot, words=count, dmem=dmem, reference_input=reference_input,
                  dmem_reference_status=reference(engine.pack_inputs(dmem)[0])[0],
                  expected_status=expected_status, status=status, cycles=cycles, trace=trace,
                  nonce=f"{nonce:08x}", signature=output[-1], signature_verified=True,
                  raw_output=output, fields=checks)
    (dest / "result.json").write_text(json.dumps(record, indent=2), encoding="utf-8")
    if status != expected_status or not all(field["passed"] for field in checks.values()):
        raise ValueError(f"Numerical or status mismatch in {dest}")
    return record


def main():
    target = json.loads((HERE / "params.json").read_text())
    new_image = HERE / "simple_spice_riscvtest.txt"
    original_image = engine.IMAGE
    original_bench = engine.NONCE_BENCH.read_text(encoding="utf-8")
    if original_bench.count("endmodule") != 1:
        raise ValueError("Unexpected simulation wrapper structure")
    engine.NONCE_BENCH = HERE / "tb_spice_nonce_monitored.sv"
    monitor = (HERE / "load_monitor.svh").read_text()
    engine.NONCE_BENCH.write_text(original_bench.replace("endmodule", monitor + "\nendmodule"), encoding="utf-8")
    inputs = [dict(target, Rb1=330000, Rb2=10000), dict(target, Rc=22000)]
    nonces = [secrets.randbits(32)]
    while len(nonces) < 2:
        candidate = secrets.randbits(32)
        if candidate != nonces[0]:
            nonces.append(candidate)
    records = []
    for i, (dmem, nonce) in enumerate(zip(inputs, nonces), 1):
        records.append(run_case(f"image_{i}", new_image, dmem, nonce, target))
    first, second = records
    if (first["raw_output"][:-1] != second["raw_output"][:-1] or first["cycles"] != second["cycles"]
            or first["signature"] == second["signature"]):
        raise ValueError("Results or cycles differed, or the signature failed to change")
    for record in records:
        trace = record["trace"]
        if trace["parameter_reads"] or trace["nonce_reads"] != 1 or not all(trace[k] > 0 for k in ("fadd", "fsub", "fmul", "fdiv")):
            raise ValueError(f"Unexpected operand or FPU trace in {record['case']}")
        if record["status"] == record["dmem_reference_status"]:
            raise ValueError("The distractor input did not distinguish the two parameter sources")
    for i, (dmem, nonce) in enumerate(zip(inputs, nonces), 1):
        control = run_case(f"control_{i}", original_image, dmem, nonce, dmem)
        if not control["trace"]["parameter_reads"]:
            raise ValueError("The monitor failed to observe parameter loads for the original image")
        records.append(control)
    report = dict(backend="Vivado XSim", cpu_root=str(engine.CPU_ROOT),
                  bin_sha256=hashlib.sha256((HERE / "simple_spice.bin").read_bytes()).hexdigest(),
                  embedded_inputs=target, runs=records)
    (HERE / "report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    for r in records:
        print(r["case"], r["status"], r["cycles"], r["trace"], r["nonce"], r["signature"])
    print({k: first["fields"][k]["measured"] for k in ("Av", "Ri", "Ro")})


if __name__ == "__main__":
    main()
