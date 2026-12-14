"""Drive real serial wires in XSim for Plan B (LOAD_IMEM_AND_RUN) and verify captured replies."""
from pathlib import Path
import secrets
import shutil
import subprocess
import sys

from regression import BASE

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'webapp'))
import engine
from board_uart import request_frame, validate_reply
from compiler import compile_for_params


def main():
    work = engine.SIM_ROOT / 'uart_waveform'
    work.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(engine.IMAGE, work / 'riscvtest.txt')

    cases = [BASE, dict(BASE, topology=2, Rc=15000)]
    frames = []
    lengths = []
    nonces = []
    for p in cases:
        packed, raw = engine.pack_inputs(p)
        compiled = compile_for_params(packed, raw)
        nonce = secrets.randbits(32)
        frame = request_frame(nonce, compiled['words'])
        nonces.append(nonce)
        frames.append(frame)
        lengths.append(len(frame))
        print(f"COMPILED topo={p['topology']} Rc={p['Rc']} words={len(compiled['words'])} "
              f"frame_bytes={len(frame)} sha256={compiled['sha256'][:12]}")

    (work / 'frame_lengths.hex').write_text(''.join(f'{n:08x}\n' for n in lengths), encoding='ascii')
    (work / 'requests.hex').write_text(''.join(f'{b:02x}\n' for b in b''.join(frames)), encoding='ascii')
    capture = work / 'responses.hex'
    capture.unlink(missing_ok=True)

    tb = ROOT / 'sim/tb_uart_spice.sv'
    cpu_sources = sorted(engine.RTL.glob('*.v'))
    app_sources = sorted(engine.APP_RTL.glob('*.v'))
    for tool, args in [
        ('xvlog', ['--relax', *cpu_sources, *app_sources]),
        ('xvlog', ['-sv', tb]),
        ('xelab', ['--relax', 'tb_uart_spice', '-s', 'link']),
        ('xsim', ['link', '-runall', '-log', 'link.log']),
    ]:
        subprocess.run([str(engine.BIN / (tool + '.bat')), *map(str, args)], cwd=work, check=True, timeout=240)

    log = (work / 'link.log').read_text(errors='replace')
    if 'UART_WAVEFORM_PASS' not in log:
        raise RuntimeError('Serial waveform checks did not finish\n' + log[-4000:])

    data = bytes.fromhex(capture.read_text())
    if len(data) != len(cases) * 88:
        raise RuntimeError(f'Incomplete wire capture: {len(data)} bytes')
    for i, nonce in enumerate(nonces):
        cycles, words = validate_reply(data[i * 88:(i + 1) * 88], nonce, {})
        print(f'WIRE VERIFIED frame={i} nonce={nonce:08x} cycles={cycles} signature={words[-1]}')


if __name__ == '__main__':
    main()
