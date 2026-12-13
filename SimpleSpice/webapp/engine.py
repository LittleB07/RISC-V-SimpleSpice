"""File ABI and serialized execution of the Vivado simulation snapshot."""
from contextlib import contextmanager
import hashlib
import math
import msvcrt
import os
from pathlib import Path
import re
import secrets
import struct
import subprocess
import sys
import time

from reference import DC, AC, STATES, reference
from board_uart import transact

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'software'))
from audit_spice import audit

_cpu_env = os.environ.get('CPU_ROOT')
if _cpu_env:
    CPU_ROOT = (ROOT / _cpu_env).resolve()
elif (ROOT.parent / 'RISCV_CPU.srcs/sources_1/new').is_dir():
    CPU_ROOT = ROOT.parent.resolve()
else:
    CPU_ROOT = (ROOT / '../RISC-V-SimpleSpice').resolve()
RTL = CPU_ROOT/'RISCV_CPU.srcs/sources_1/new'
APP_RTL = ROOT/'rtl'
BENCH = ROOT/'sim/tb_simple_spice.sv'
NONCE_BENCH = BENCH.with_name('tb_spice_nonce.sv')
IMAGE = ROOT/'software/simple_spice_riscvtest.txt'
SIM_ROOT = ROOT/'build/sim'
WORK = SIM_ROOT/'simple_spice'
BIN = Path(os.environ.get('VIVADO_BIN', 'C:/Xilinx/Vivado/2019.1/bin'))
FIELDS = 'Vcc Rb1 Rb2 Rc Re Rl Rs beta Vbe Vt Va'.split()
LIMITS = dict(Vcc=(.5,100), Rb1=(1,1e8), Rb2=(1,1e8), Rc=(0,1e8),
              Re=(1,1e8), Rl=(1,1e8), Rs=(0,1e8), beta=(1,1000),
              Vbe=(.3,1.2), Vt=(.005,.1), Va=(0,10000))

def pack_inputs(p):
    if not isinstance(p,dict) or set(p) != set(FIELDS+['topology','bypass_ce']):
        raise ValueError('请输入完整的电路参数。')
    for k, allowed in [('topology',range(3)),('bypass_ce',range(2))]:
        if type(p[k]) is not int or p[k] not in allowed:
            raise ValueError(f'{k} 取值无效')
    words = [p['topology'],p['bypass_ce']]
    params = p.copy()
    for k in FIELDS:
        low, high = LIMITS[k]
        v = p[k]
        if type(v) not in (float,int) or not low <= v <= high:
            raise ValueError(f'{k} 的允许范围为 {low:g} 至 {high:g}（SI 单位）')
        if k == 'Rc' and p['topology'] != 2 and v < 1:
            raise ValueError('共射和共基电路要求 Rc ≥ 1 Ω')
        if k in ('Va','Rc','Rs') and 0 < v < .001:
            raise ValueError(f'{k} 可以设为零，正值须至少为 0.001')
        data = struct.pack('<f', float(v) if v else 0.0)
        words.append(int.from_bytes(data,'little'))
        params[k] = struct.unpack('<f',data)[0]
    return params, [f'{v:08x}' for v in words]

@contextmanager
def simulation_lock():
    WORK.mkdir(parents=True,exist_ok=True)
    with (WORK/'run.lock').open('a+b') as lock:
        lock.seek(0)
        end = time.monotonic()+180
        while True:
            try:
                msvcrt.locking(lock.fileno(),msvcrt.LK_NBLCK,1)
                break
            except OSError:
                if time.monotonic() > end:
                    raise RuntimeError('等待 XSim 超时')
                time.sleep(.1)
        try:
            yield
        finally:
            lock.seek(0)
            msvcrt.locking(lock.fileno(),msvcrt.LK_UNLCK,1)

def command(name, args, timeout):
    program = BIN/(name+'.bat')
    proc = subprocess.Popen([str(program),*map(str,args)], cwd=WORK,
                            stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    try:
        data,_ = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        subprocess.run(['taskkill','/F','/T','/PID',str(proc.pid)],capture_output=True)
        data,_ = proc.communicate()
        raise RuntimeError(f'{name} 超时 ({timeout}s)\n'+data.decode(errors='replace')[-8000:])
    log = data.decode(errors='replace')
    if proc.returncode or re.search(r'^(ERROR:|Fatal:)',log,re.M):
        raise RuntimeError(f'{name} 退出码 {proc.returncode}\n{log[-8000:]}')
    return log

def execute(raw, nonce):
    with simulation_lock():
        sources = sorted(RTL.glob('*.v'))
        if not (RTL/'top.v').is_file():
            raise FileNotFoundError(f'找不到 CPU 顶层文件 {RTL / "top.v"}，请检查 CPU_ROOT。')
        image = IMAGE.read_bytes()
        tokens = image.split()
        if not all(re.fullmatch(rb'[0-9a-fA-F]{8}', word) for word in tokens):
            raise RuntimeError('指令镜像包含无效的 32 位十六进制字')
        code = [int(x,16) for x in tokens]
        audit(code)
        digest = hashlib.sha256(image)
        for f in [*sources,BENCH,NONCE_BENCH]:
            digest.update(str(f.resolve()).encode())
            digest.update(f.read_bytes())
        for tool in ('xvlog','xelab','xsim'):
            path = BIN/(tool+'.bat')
            digest.update(str((path.resolve(),path.stat().st_mtime_ns)).encode())
        key = digest.hexdigest()
        stamp = WORK/'snapshot.sha256'
        reuse = (stamp.exists() and stamp.read_text() == key and
                 (WORK/'xsim.dir/spice/xsimk.exe').exists())
        # Both the unchanged mem_inst initializer and the bench load runtime files.
        for name in ('simple_spice_riscvtest.txt','riscvtest.txt'):
            target = WORK/name
            if not target.exists() or target.read_bytes() != image:
                target.write_bytes(image)
        if not reuse:
            stamp.unlink(missing_ok=True)
            command('xvlog',['--relax',*sources],120)
            command('xvlog',['-sv',BENCH,NONCE_BENCH],120)
            command('xelab',['--relax','tb_spice_nonce','-s','spice'],180)
            stamp.write_text(key)
        (WORK/'spice_input.hex').write_text('\n'.join(raw)+'\n', encoding='ascii')
        output = WORK/'spice_output.txt'
        (WORK/'nonce.hex').write_text(f'{nonce:08x}\n',encoding='ascii')
        signature_file = WORK/'signature.hex'
        signature_file.unlink(missing_ok=True)
        output.unlink(missing_ok=True)
        log = command('xsim',['spice','-runall','-log','spice.log'],60)
        if 'SIMPLE_SPICE_DONE' not in log or not output.exists():
            raise RuntimeError('未收到 CPU 完成标志\n'+log[-8000:])
        lines = output.read_text().splitlines()
        if (len(lines)!=20 or not lines[0].isdigit() or not 0<int(lines[0])<=50000 or
            not all(re.fullmatch('[0-9a-fA-F]{8}',w) for w in lines[1:]) or
            int(lines[-1],16)!=0x53504345 or int(lines[1],16)>=len(STATES)):
            raise RuntimeError('CPU 输出格式或魔数错误\n'+output.read_text()+log[-2000:])
        sig = signature_file.read_text().strip()
        if not re.fullmatch('[0-9a-fA-F]{8}',sig):
            raise RuntimeError('XSim 未读到完整的 CPU 签名')
        expected = nonce ^ int(lines[1],16) ^ int(lines[15],16) ^ int(lines[17],16) ^ int(lines[18],16) ^ 0x53504345
        if int(sig,16) != expected:
            raise RuntimeError('XSim CPU 签名核验失败')
        return int(lines[0]),lines[1:]+[sig],len(code),reuse,key

def display_value(v):
    return '∞' if v == math.inf else v

def analyze(payload, mode='xsim', port=None):
    p, raw = pack_inputs(payload)
    nonce = secrets.randbits(32)
    start = time.monotonic()
    trace = None
    if mode == 'xsim':
        cycles, out, count, reused, snapshot = execute(raw, nonce)
    elif mode == 'basys3':
        cycles, out, trace = transact(port, nonce, raw)
        count = len(IMAGE.read_bytes().split())
        reused, snapshot = False, None
    else:
        raise ValueError('未知执行模式')
    seconds = time.monotonic()-start
    status = STATES[int(out[0],16)]
    reference_status, ref = reference(p)
    rows = []
    ok = status == reference_status
    for k, word in zip(DC+AC,out[1:-1]):
        v = struct.unpack('>f',bytes.fromhex(word))[0]
        if k in AC and status != 'ACTIVE' and word.lower()=='7fc00000':
            v = None
        elif v is not None and not math.isfinite(v) and not (k=='ro' and v==math.inf and p['Va']==0):
            raise RuntimeError(f'CPU 返回异常值 {k}=0x{word}')
        r = ref[k]
        err = None
        if r is None or v is None or r == math.inf or v == math.inf:
            matched = v == r
        elif r == 0:
            matched = v == 0
            err = 0.0 if matched else None
        else:
            err = abs((v-r)/r)
            matched = err < 1e-4
        ok = ok and matched
        rows.append(dict(name=k,cpu=display_value(v),ref=display_value(r),error=err,passed=matched))
    return dict(status=status,reference_status=reference_status,passed=ok,rows=rows,
                cycles=cycles,microseconds=cycles/100,words=count,seconds=seconds,
                reused=reused,snapshot=snapshot,raw_input=raw+[f'{nonce:08x}'],raw_output=out,
                mode=mode,uart=trace)
