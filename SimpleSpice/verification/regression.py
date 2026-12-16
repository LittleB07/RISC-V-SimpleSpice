"""Run all named teaching cases through HTTP -> Vivado XSim -> actual CPU stores."""
import argparse
import json
import sys
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import HTTPError
import platform

BASE = dict(topology=0,bypass_ce=1,Vcc=12,Rb1=47000,Rb2=10000,Rc=2200,
            Re=1000,Rl=10000,Rs=600,beta=100,Vbe=.7,Vt=.026,Va=100)
# Hand-selected regression inputs and expected operating region only.
CASES = [
    ('CE / 交流旁路',{},'ACTIVE'),
    ('CE / 交流旁路，忽略厄利效应',dict(Va=0),'ACTIVE'),
    ('CE / 射极负反馈',dict(bypass_ce=0),'ACTIVE'),
    ('CE / 射极负反馈，理想信号源',dict(bypass_ce=0,Rs=0,Va=0),'ACTIVE'),
    ('CB / 有限源电阻',dict(topology=1,Rs=50),'ACTIVE'),
    ('CB / 理想信号源',dict(topology=1,Rs=0,Va=0),'ACTIVE'),
    ('CC / 集电极接电源',dict(topology=2,Rc=0),'ACTIVE'),
    ('CC / 集电极交流旁路',dict(topology=2,Rc=470,Rl=2200,Va=0),'ACTIVE'),
    ('CE / 截止',dict(Rb1=330000,Rb2=10000),'CUTOFF'),
    ('CE / 饱和',dict(Rc=15000),'SATURATION'),
    ('CB / 截止',dict(topology=1,Rb1=330000),'CUTOFF'),
    ('CC / 饱和',dict(topology=2,Rc=15000),'SATURATION')]
def post(url,p):
    req = Request(url+'/api/run',headers={'Content-Type':'application/json'},
                  data=json.dumps(p).encode())
    try:
        with urlopen(req,timeout=240) as response:
            return json.load(response)
    except HTTPError as e:
        raise RuntimeError(e.read().decode()) from e

def fmt(v):
    if v is None:
        return '—'
    return f'{v:.9g}' if isinstance(v,float) else str(v)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--url',default='http://127.0.0.1:8765')
    parser.add_argument('--report',type=Path)
    args = parser.parse_args()
    details, overview = [],[]
    failures = 0
    for name,changes,expected in CASES:
        p = dict(BASE,**changes)
        try:
            d = post(args.url, dict(mode='xsim', params=p))
            passed = d['passed'] and d['status']==expected
            maximum = max(r['error'] or 0 for r in d['rows'])
            overview.append(f"| {name} | {d['status']} | {d['cycles']} | {maximum:.3g} | {d['seconds']:.2f} | {'通过' if passed else '失败'} |")
            details += [f"## {name}", "",f"预期工作区 {expected}，CPU {d['status']}，Python {d['reference_status']}。",
                        "",f"输入参数（SI） `{json.dumps(p)}`","",
                        f"输入字 `{' '.join(d['raw_input'])}`","",
                        f"输出字 `{' '.join(d['raw_output'])}`","",
                        f"机器码 {d['words']} 字，快照 SHA-256 `{d['snapshot']}`，复用快照 {d['reused']}。","",
                        "| 指标 | CPU binary32 | Python float64 | 相对误差 | 核对 |",
                        "|---|---:|---:|---:|---|"]
            for r in d['rows']:
                details.append(f"| {r['name']} | {fmt(r['cpu'])} | {fmt(r['ref'])} | {fmt(r['error'])} | {'通过' if r['passed'] else '失败'} |")
            details.append("")
            print(overview[-1],flush=True)
            failures += int(not passed)
        except Exception as e:
            failures += 1
            overview.append(f"| {name} | 执行错误 | — | — | — | 失败 |")
            details += [f"## {name}", "", "```text",str(e),"```",""]
            print(str(e),file=sys.stderr,flush=True)
    if args.report:
        lines = ["# SimpleSpice 电路回归实测记录","",
                 f"Python {platform.python_version()}，通过 HTTP POST /api/run 运行全部 {len(CASES)} 组人工选取的教学用例。失败 {failures} 组。",
                 "CPU 输入先转换为 binary32，Python 使用同一组输入，通过 float64 节点方程求解。有限非零参考值要求相对误差 < 1e-4。零、无穷大和无效字段分别核对。","",
                 "| 用例 | 工作区 | CPU 周期 | 最大相对误差 | 仿真调用时间（秒） | 结果 |",
                 "|---|---|---:|---:|---:|---|",*overview,"",*details]
        args.report.write_text('\n'.join(lines)+'\n',encoding='utf-8')
    return bool(failures)

if __name__=='__main__':
    sys.exit(main())
