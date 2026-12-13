"""Drive real serial wires in XSim and check captured frames with the host decoder."""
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

def main():
    work = engine.SIM_ROOT/'uart_waveform'
    work.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(engine.IMAGE, work/'riscvtest.txt')
    frames = []
    nonces = []
    for p in [BASE, BASE, dict(BASE, topology=2, Rc=15000)]:
        _, raw = engine.pack_inputs(p)
        nonce = secrets.randbits(32)
        nonces.append(nonce)
        frames.append(request_frame(nonce, raw))
    (work/'requests.hex').write_text(''.join(f'{b:02x}\n' for b in b''.join(frames)))
    capture = work/'responses.hex'
    capture.unlink(missing_ok=True)
    tb = ROOT/'sim/tb_uart_spice.sv'
    sources = sorted(engine.RTL.glob('*.v')) + sorted(engine.APP_RTL.glob('*.v'))
    for tool,args in [('xvlog',['--relax',*sources]),
                      ('xvlog',['-sv',tb]),('xelab',['--relax','tb_uart_spice','-s','link']),
                      ('xsim',['link','-runall','-log','link.log'])]:
        subprocess.run([str(engine.BIN/(tool+'.bat')),*map(str,args)],cwd=work,check=True,timeout=240)
    if 'UART_WAVEFORM_PASS' not in (work/'link.log').read_text(errors='replace'):
        raise RuntimeError('Serial waveform checks did not finish')
    data = bytes.fromhex(capture.read_text())
    if len(data)!=3*88:
        raise RuntimeError('Incomplete wire capture')
    for i,nonce in enumerate(nonces):
        cycles,words = validate_reply(data[i*88:(i+1)*88],nonce,{})
        print(f'WIRE VERIFIED nonce={nonce:08x} cycles={cycles} signature={words[-1]}')

if __name__=='__main__':
    main()
