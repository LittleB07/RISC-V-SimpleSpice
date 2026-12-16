"""Plan B execution engine: dynamic GCC build -> audit -> XSim or Basys3 IMEM UART."""
from contextlib import contextmanager
import hashlib
import math
import os
from pathlib import Path
import re
import secrets
import struct
import subprocess
import sys
import time

from my_reference import DC, AC, STATES, reference
from board_uart import transact
from compiler import FIELDS, compile_for_params

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'software'))
from audit_spice import audit


def _resolve_rtl_dir():
    cpu_env = os.environ.get('CPU_ROOT')
    candidates = []
    if cpu_env:
        base = (ROOT / cpu_env).resolve()
        candidates.extend([base / 'Project5.srcs/sources_1/new', base / 'RISCV_CPU.srcs/sources_1/new', base])
    candidates.extend([
        ROOT.parent / 'Project5/Project5.srcs/sources_1/new',
        ROOT.parent / 'RISCV_CPU.srcs/sources_1/new',
        ROOT / '../RISC-V-SimpleSpice/Project5/Project5.srcs/sources_1/new',
        ROOT / '../RISC-V-SimpleSpice/RISCV_CPU.srcs/sources_1/new',
    ])
    for c in candidates:
        if (c / 'top.v').is_file():
            return c.resolve()
    return (ROOT.parent / 'Project5/Project5.srcs/sources_1/new').resolve()


def _resolve_vivado_bin():
    env = os.environ.get('VIVADO_BIN')
    if env:
        return Path(env)
    for c in (Path('D:/Xilinx/Vivado/2019.1/bin'), Path('C:/Xilinx/Vivado/2019.1/bin')):
        if (c / 'xsim.bat').is_file():
            return c
    return Path('D:/Xilinx/Vivado/2019.1/bin')


RTL = _resolve_rtl_dir()
CPU_ROOT = RTL.parents[2] if len(RTL.parents) >= 3 else RTL.parent
APP_RTL = ROOT / 'rtl'
BENCH = ROOT / 'sim/tb_simple_spice.sv'
NONCE_BENCH = BENCH.with_name('tb_spice_nonce.sv')
IMAGE = ROOT / 'software/simple_spice_riscvtest.txt'
SIM_ROOT = ROOT / 'build/sim'
WORK = SIM_ROOT / 'simple_spice'
BIN = _resolve_vivado_bin()

LIMITS = dict(Vcc=(.5, 100), Rb1=(1, 1e8), Rb2=(1, 1e8), Rc=(0, 1e8),
              Re=(1, 1e8), Rl=(1, 1e8), Rs=(0, 1e8), beta=(1, 1000),
              Vbe=(.3, 1.2), Vt=(.005, .1), Va=(0, 10000))


def pack_inputs(p):
    if not isinstance(p, dict) or set(p) != set(FIELDS + ['topology', 'bypass_ce']):
        raise ValueError('请输入完整的电路参数。')
    for k, allowed in [('topology', range(3)), ('bypass_ce', range(2))]:
        if type(p[k]) is not int or p[k] not in allowed:
            raise ValueError(f'{k} 取值无效')
    words = [p['topology'], p['bypass_ce']]
    params = p.copy()
    for k in FIELDS:
        low, high = LIMITS[k]
        v = p[k]
        if type(v) not in (float, int) or isinstance(v, bool) or not math.isfinite(v):
            raise ValueError(f'{k} 必须为有限数值')
        if not low <= v <= high:
            raise ValueError(f'{k} 的允许范围为 {low:g} 至 {high:g}（SI 单位）')
        if k == 'Rc' and p['topology'] != 2 and v < 1:
            raise ValueError('共射和共基电路要求 Rc ≥ 1 Ω')
        if k in ('Va', 'Rc', 'Rs') and 0 < v < .001:
            raise ValueError(f'{k} 可以设为零，正值须至少为 0.001')
        data = struct.pack('<f', float(v) if v else 0.0)
        words.append(int.from_bytes(data, 'little'))
        params[k] = struct.unpack('<f', data)[0]

    # Guard against CC topology with Rc == 0 entering saturation branch (div by Rc == 0)
    if params['topology'] == 2 and params['Rc'] == 0:
        rb = 1.0 / (1.0 / params['Rb1'] + 1.0 / params['Rb2'])
        vth = params['Vcc'] * rb / params['Rb1']
        if vth > params['Vbe']:
            ib = (vth - params['Vbe']) / (rb + (params['beta'] + 1.0) * params['Re'])
            ve = (params['beta'] + 1.0) * ib * params['Re']
            if params['Vcc'] - ve <= 0.2:
                raise ValueError('共集电路在 Rc = 0 Ω 且进入饱和区（Vce ≤ 0.2 V）时会触发饱和支路除零，请增大 Rc 或调整偏置。')
    return params, [f'{v:08x}' for v in words]


@contextmanager
def simulation_lock():
    import msvcrt  # Only the Windows XSim driver needs this lock.
    WORK.mkdir(parents=True, exist_ok=True)
    with (WORK / 'run.lock').open('a+b') as lock:
        lock.seek(0)
        end = time.monotonic() + 180
        while True:
            try:
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
                break
            except OSError:
                if time.monotonic() > end:
                    raise RuntimeError('等待 XSim 超时')
                time.sleep(.1)
        try:
            yield
        finally:
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)


def command(name, args, timeout):
    program = BIN / (name + '.bat')
    proc = subprocess.Popen([str(program), *map(str, args)], cwd=WORK,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    try:
        data, _ = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        subprocess.run(['taskkill', '/F', '/T', '/PID', str(proc.pid)], capture_output=True)
        data, _ = proc.communicate()
        raise RuntimeError(f'{name} 超时 ({timeout}s)\n' + data.decode(errors='replace')[-8000:])
    log = data.decode(errors='replace')
    if proc.returncode or re.search(r'^(ERROR:|Fatal:)', log, re.M):
        raise RuntimeError(f'{name} 退出码 {proc.returncode}\n{log[-8000:]}')
    return log


def execute(nonce, image_bytes):
    with simulation_lock():
        sources = sorted(RTL.glob('*.v'))
        if not (RTL / 'top.v').is_file():
            raise FileNotFoundError(f'找不到 CPU 顶层文件 {RTL / "top.v"}，请检查 CPU_ROOT。')
        tokens = image_bytes.split()
        if not all(re.fullmatch(rb'[0-9a-fA-F]{8}', word) for word in tokens):
            raise RuntimeError('指令镜像包含无效的 32 位十六进制字')
        code = [int(x, 16) for x in tokens]
        audit(code)
        digest = hashlib.sha256()
        for f in [*sources, BENCH, NONCE_BENCH]:
            digest.update(str(f.resolve()).encode())
            digest.update(f.read_bytes())
        for tool in ('xvlog', 'xelab', 'xsim'):
            path = BIN / (tool + '.bat')
            digest.update(str((path.resolve(), path.stat().st_mtime_ns)).encode())
        key = digest.hexdigest()
        stamp = WORK / 'snapshot.sha256'
        reuse = (stamp.exists() and stamp.read_text() == key and
                 (WORK / 'xsim.dir/spice/xsimk.exe').exists())
        for name in ('simple_spice_riscvtest.txt', 'riscvtest.txt'):
            (WORK / name).write_bytes(image_bytes)
        if not reuse:
            stamp.unlink(missing_ok=True)
            command('xvlog', ['--relax', *sources], 120)
            command('xvlog', ['-sv', BENCH, NONCE_BENCH], 120)
            command('xelab', ['--relax', 'tb_spice_nonce', '-s', 'spice'], 180)
            stamp.write_text(key)
        # The unchanged simulation bench expects 13 unused words before nonce.
        (WORK / 'spice_input.hex').write_text('\n'.join(['00000000'] * 13) + '\n', encoding='ascii')
        output = WORK / 'spice_output.txt'
        (WORK / 'nonce.hex').write_text(f'{nonce:08x}\n', encoding='ascii')
        signature_file = WORK / 'signature.hex'
        signature_file.unlink(missing_ok=True)
        output.unlink(missing_ok=True)
        log = command('xsim', ['spice', '-runall', '-log', 'spice.log'], 60)
        if 'SIMPLE_SPICE_DONE' not in log or not output.exists():
            raise RuntimeError('未收到 CPU 完成标志\n' + log[-8000:])
        lines = output.read_text().splitlines()
        if (len(lines) != 20 or not lines[0].isdigit() or not 0 < int(lines[0]) <= 50000 or
                not all(re.fullmatch('[0-9a-fA-F]{8}', w) for w in lines[1:]) or
                int(lines[-1], 16) != 0x53504345 or int(lines[1], 16) >= len(STATES)):
            raise RuntimeError('CPU 输出格式或魔数错误\n' + output.read_text() + log[-2000:])
        sig = signature_file.read_text().strip()
        if not re.fullmatch('[0-9a-fA-F]{8}', sig):
            raise RuntimeError('XSim 未读到完整的 CPU 签名')
        expected = nonce ^ int(lines[1], 16) ^ int(lines[15], 16) ^ int(lines[17], 16) ^ int(lines[18], 16) ^ 0x53504345
        if int(sig, 16) != expected:
            raise RuntimeError('XSim CPU 签名核验失败')
        return int(lines[0]), lines[1:] + [sig], len(code), reuse, key


def display_value(v):
    if v is None:
        return None
    if isinstance(v, float):
        if math.isnan(v):
            return 'NaN'
        if math.isinf(v):
            return '∞' if v > 0 else '-∞'
    return v


def _build_warnings(p, status, ref_status, ref, cpu_vals, cycles):
    warnings = []
    if p['Rb2'] < 100 or p['Rb1'] < 100:
        warnings.append(dict(
            level='warn',
            code='LOW_BIAS_R',
            message=f"偏置电阻过小（Rb1={p['Rb1']:g} Ω, Rb2={p['Rb2']:g} Ω），可能导致偏置电流过大或单精度有效位损失。"
        ))
    if p['Re'] < 10:
        warnings.append(dict(
            level='warn',
            code='LOW_RE',
            message=f"射极电阻 Re={p['Re']:g} Ω 极小，直流电流可能远超常规小信号三极管范围。"
        ))
    vth = ref.get('Vth')
    vce = ref.get('Vce')
    if vth is not None and abs(vth - p['Vbe']) < 0.02:
        warnings.append(dict(
            level='warn',
            code='CUTOFF_BOUNDARY',
            message=f"当前 Vth ({vth:.4f} V) 极接近 Vbe ({p['Vbe']:g} V)，处于截止/放大临界点，32 位单精度与 64 位参考可能出现边界差异。"
        ))
    if status != 'CUTOFF' and vce is not None and abs(vce - 0.2) < 0.05:
        warnings.append(dict(
            level='warn',
            code='SAT_BOUNDARY',
            message=f"当前 Vce ({vce:.4f} V) 极接近饱和边界 0.2 V，32 位单精度与 64 位参考可能存在切换差异。"
        ))
    if status != ref_status:
        warnings.append(dict(
            level='warn',
            code='REGION_DIFF',
            message=f"单精度 CPU 判定为 {status}，64 位参考判定为 {ref_status}（多由临界区舍入差异引起，非硬件故障）。"
        ))

    ic = cpu_vals.get('Ic')
    vce_cpu = cpu_vals.get('Vce')
    if isinstance(ic, (int, float)) and math.isfinite(ic):
        if ic > 0.1:
            warnings.append(dict(
                level='info',
                code='HIGH_IC',
                message=f"直流集电极电流 Ic = {ic*1000:.1f} mA（> 100 mA），已超出常规小信号 NPN 管安全电流。"
            ))
        if isinstance(vce_cpu, (int, float)) and math.isfinite(vce_cpu) and ic * vce_cpu > 0.5:
            warnings.append(dict(
                level='info',
                code='HIGH_POWER',
                message=f"三极管静态功耗 Pc = {ic*vce_cpu:.2f} W（> 0.5 W），已超出常规小信号管耗散功率。"
            ))

    # Basys3 4-digit auto-ranging 7-segment display (with dp & minus sign) range hints
    seg_notes = []
    if cycles > 9999:
        seg_notes.append('cycles > 9999 在 SW=00 将钳位显示 9999')
    if status == 'ACTIVE':
        av = cpu_vals.get('Av')
        ri = cpu_vals.get('Ri')
        ro = cpu_vals.get('Ro')
        if isinstance(av, (int, float)) and math.isfinite(av):
            if av < 0 and abs(av) >= 1000:
                seg_notes.append('负增益 |Av| ≥ 1000 在 SW=01 将钳位显示 -999')
            elif av > 0 and av >= 10000:
                seg_notes.append('正增益 Av ≥ 10000 在 SW=01 将钳位显示 9999')
            elif 0 < abs(av) < (0.01 if av < 0 else 0.001):
                seg_notes.append('|Av| 低于 SW=01 最低显示分辨率将显示 0')
        if isinstance(ri, (int, float)) and math.isfinite(ri):
            if ri >= 1e7:
                seg_notes.append('Ri ≥ 10 MΩ 在 SW=10 将钳位显示 9999 kΩ')
            elif 0 < ri < 1:
                seg_notes.append('Ri < 1 Ω 在 SW=10（0.001 kΩ 步进）将显示 0.000')
        if isinstance(ro, (int, float)) and math.isfinite(ro):
            if ro >= 1e7:
                seg_notes.append('Ro ≥ 10 MΩ 在 SW=11 将钳位显示 9999 kΩ')
            elif 0 < ro < 1:
                seg_notes.append('Ro < 1 Ω 在 SW=11（0.001 kΩ 步进）将显示 0.000')
    if seg_notes:
        warnings.append(dict(
            level='info',
            code='BOARD_DISPLAY_CLAMP',
            message='Basys3 4 位自动量程数码管提示：' + '；'.join(seg_notes) + '（完整精确值以本页为准）。'
        ))
    return warnings


def analyze(payload, mode='basys3', port=None):
    p, raw = pack_inputs(payload)
    nonce = secrets.randbits(32)
    t_start = time.monotonic()

    compiled = compile_for_params(p, raw)

    t_exec_start = time.monotonic()
    trace = None
    if mode == 'xsim':
        cycles, out, count, reused, snapshot = execute(nonce, compiled['image_bytes'])
    elif mode == 'basys3':
        cycles, out, trace = transact(port, nonce, compiled['words'])
        count = len(compiled['words'])
        reused, snapshot = False, None
    else:
        raise ValueError('未知执行模式')
    t_exec_end = time.monotonic()
    seconds = t_exec_end - t_start

    status = STATES[int(out[0], 16)]
    reference_status, ref = reference(p)
    rows = []
    cpu_vals = {}
    ok = status == reference_status
    nonfinite_fields = []
    for k, word in zip(DC + AC, out[1:-1]):
        v = struct.unpack('>f', bytes.fromhex(word))[0]
        if k in AC and status != 'ACTIVE' and word.lower() == '7fc00000':
            v = None
        elif v is not None and not math.isfinite(v) and not (k == 'ro' and v == math.inf and p['Va'] == 0):
            nonfinite_fields.append(f'{k}=0x{word}')
        cpu_vals[k] = v
        r = ref[k]
        err = None
        if r is None or v is None:
            matched = v == r
        elif isinstance(v, float) and math.isnan(v):
            matched = False
        elif r == math.inf or v == math.inf:
            matched = v == r
        elif r == 0:
            matched = v == 0
            err = 0.0 if matched else None
        else:
            err = abs((v - r) / r)
            matched = math.isfinite(err) and err < 1e-4
        ok = ok and matched
        rows.append(dict(name=k, cpu=display_value(v), ref=display_value(r),
                         error=err if (err is not None and math.isfinite(err)) else None,
                         passed=matched))

    warnings = _build_warnings(p, status, reference_status, ref, cpu_vals, cycles)
    if nonfinite_fields:
        warnings.insert(0, dict(
            level='error',
            code='NONFINITE_RESULT',
            message='检测到单精度溢出或非有限结果（' + ', '.join(nonfinite_fields) + '），请检查阻值是否过于极端。'
        ))

    pipeline = dict(
        generate_ms=compiled['timings']['generate_ms'],
        compile_ms=compiled['timings']['compile_ms'],
        audit_ms=compiled['timings']['audit_ms'],
        execute_ms=(t_exec_end - t_exec_start) * 1000,
        total_ms=seconds * 1000,
    )
    artifacts = dict(
        c_params=compiled['c_params'],
        c_source=compiled['c_source'],
        asm=compiled['asm'],
        dis=compiled['dis'],
        instructions=compiled['instructions'],
        hex_lines=compiled['hex_lines'],
        changed_param_lines=compiled['changed_param_lines'],
        changed_indices=compiled['changed_indices'],
        sha256=compiled['sha256'],
        rodata_bytes=compiled['rodata_bytes'],
        audit=compiled['audit'],
        links=compiled['links'],
    )
    return dict(
        status=status,
        reference_status=reference_status,
        passed=ok,
        warnings=warnings,
        rows=rows,
        cycles=cycles,
        microseconds=cycles / 100,
        words=count,
        seconds=seconds,
        reused=reused,
        snapshot=snapshot,
        raw_input=raw + [f'{nonce:08x}'],
        raw_output=out,
        mode=mode,
        uart=trace,
        pipeline=pipeline,
        artifacts=artifacts,
    )
