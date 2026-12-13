"""Compare a real XSim trace to the model, preserving independent event streams."""
from pathlib import Path
import re,json,sys
from collections import defaultdict,Counter
from reference import model, families, source, MASK, R,I,LOAD,STORE,BRANCH
from vectors import OPS,imm_word,split_offset,jump_word
from fp_reference import instruction
from pipeline_check import inspect_pipeline
def encode(op,p):
 d=p[0]
 if op in R:
  f,g=R[op];return g<<25|p[2]<<20|p[1]<<15|f<<12|d<<7|0x33
 if op in I or op in LOAD or op=='JALR':
  oc,f=(0x13,I[op]) if op in I else (3,LOAD[op]) if op in LOAD else (0x67,0)
  return imm_word(oc,d,f,p[1],p[2]|(0x400 if op=='SRAI' else 0))
 if op in STORE:return split_offset(p[2],False)|p[0]<<20|p[1]<<15|STORE[op]<<12|0x23
 if op in BRANCH:return split_offset(p[2],True)|p[1]<<20|p[0]<<15|BRANCH[op]<<12|0x63
 if op in ('LUI','AUIPC'):return p[1]<<12|d<<7|(0x37 if op=='LUI' else 0x17)
 if op=='JAL':return jump_word(d,p[1])
 return instruction(op,d,p[1],p[2],p[3])
def read(log):
 groups={};current=None
 for l in Path(log).read_text(encoding='utf8',errors='replace').splitlines():
  if l.startswith('BEGIN '):current=l.split()[1];assert current not in groups;groups[current]=defaultdict(list)
  if current is None:continue
  k=l.split(' ',1)[0]
  if k not in {'BEGIN','ROM','INPUT','WB','BR','JUMP','MEM','FP','WAIT','REG','RAM','END','FETCH','EXEC','PIPE'}:continue
  fields={j:int(v,16 if j in ['ins','val','addr','next','lanes','d','e','m','a','b'] else 10) for j,v in re.findall(r'(\w+)=(\S+)',l)}
  groups[current][k].append(fields)
  if k=='END':current=None
 assert current is None
 return groups
def eq(a,b,where):
 if a!=b:raise ValueError(f'{where}: expected {a}, got {b}')
def check(path,selection):
 g=read(path); names=families() if selection=='all' else [selection]
 eq(names,list(g),'testbenches'); covered=set();hazards={}
 for n,obs in g.items():
  spec=model(n);init,prog=source(n);covered.update(s['op'] for s in spec['steps'])
  eq(init,{x['r']:x['val'] for x in obs['INPUT']},n+' inputs')
  eq([(i*4,encode(op,p)) for i,(op,p) in enumerate(prog)]+[(len(prog)*4,0x6f)],[(s['pc'],s['ins']) for s in obs['ROM']],n+' ROM')
  eq([(step['pc'],encode(step['op'],step['args'])) for step in spec['steps']],
     [(e['pc'],e['ins']) for e in obs['EXEC']],n+' executed machine words')
  hazards[n]=inspect_pipeline(obs,spec)
  fetched={(e['pc'],e['ins']) for e in obs['FETCH']}
  for e in obs['EXEC']:
   if (e['pc'],e['ins']) not in fetched:raise ValueError(n+' executed word did not appear on fetch bus')
  for k,typ,fields in [('WB','wb',['pc','rd','val']),('BR','branch',['pc','go','next']),('JUMP','jump',['pc','next'])]:
   eq(spec[typ],[tuple(r[x] for x in fields) for r in obs[k]],n+' '+k)
  eq(spec['mem'],[(r['pc'],r['wr'],r['addr'],r['lanes'] if r['wr'] else None,r['val'] if r['wr'] else None) for r in obs['MEM']],n+' memory')
  eq(list(enumerate(spec['regs'])),[(r['r'],r['val']) for r in obs['REG']],n+' final registers')
  eq(spec['ram'],[r['val'] for r in obs['RAM']],n+' final RAM')
  for s in spec['steps']:
   if s['op'].startswith('F'):
    events=[(e['start'],e['done']) for e in obs['FP'] if e['pc']==s['pc']]
    eq([(1,0),(0,1)], events,n+' FPU handshake')
  print(f'{n:8s} {len(spec["steps"]):2} executed instructions, {len(obs["WB"]):2} checked writebacks')
 if selection=='all':eq(sorted(OPS),sorted(covered),'executed instruction types')
 out=Path(path).parent
 (out/'pipeline.json').write_text(json.dumps(hazards,indent=2),encoding='utf8')
 (out/'observed.json').write_text(json.dumps(g,indent=1),encoding='utf8')
 table=['# 分类仿真实测结果','',f'{len(g)} 个测试模块，实际执行 {len(covered)} 种指令。下列机器码来自执行级的实际取样，已与取指总线及独立编码核对。','']
 for f,obs in g.items():
  table.extend(['',f'## tb_{f}.v','', '| 指令 | 机器码 | 输入数据 | 预期结果 | 实际结果 |','|---|---|---|---|---|'])
  for step in model(f)['steps']:
   op,pc=step['op'],step['pc'];dest=step['rd'];a,b=step['a'],step['b']
   ins=next(e['ins'] for e in obs['EXEC'] if e['pc']==pc)
   operands=', '.join(f'0x{x&MASK:08x}' for x in (a,b) if x is not None)
   if op.startswith('F'):operands+=f", rm={step['args'][3]}"
   if op in STORE:
    loc='内存整字';ref=step['detail'];act=f"{obs['RAM'][1]['val']:08x}"
   elif op in BRANCH:
    ev=next(r for r in obs['BR'] if r['pc']==pc);loc='下一 PC';ref=f"{step['next']:08x}";act=f"{ev['next']:08x}"
   elif dest==0:
    loc='x0';ref='00000000';act=f"{obs['REG'][0]['val']:08x}"
   else:
    ev=next(r for r in obs['WB'] if r['pc']==pc);loc=f'x{dest}';ref=f"{step['val']:08x}";act=f"{ev['val']:08x}"
    if op in ('JAL','JALR'):
     j=next(r for r in obs['JUMP'] if r['pc']==pc);ref+=f" / PC={step['next']:08x}";act+=f" / PC={j['next']:08x}"
   eq(ref,act,f+' result table')
   table.append(f"| {op} | `{ins:08x}` | {operands} | {loc}={ref} | {loc}={act} |")
 (out/'instruction_results.md').write_text('\n'.join(table)+'\n',encoding='utf8')
 (out/'summary.json').write_text(json.dumps({'modules':len(g),'instruction_types':sorted(covered),'writebacks':sum(len(x['WB']) for x in g.values()),'end_ns':g[names[-1]]['END'][0]['t'],'failed':0},indent=2),encoding='utf8')
 print(f'CHECK_PASS families={len(g)} types={len(covered)}')
if __name__=='__main__':check(sys.argv[1],sys.argv[2])

