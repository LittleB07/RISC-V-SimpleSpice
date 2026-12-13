"""Independent architectural model for the straight-line and control-flow classroom programs."""
from pathlib import Path
import re, sys
BASE=Path(__file__).resolve().parents[1]/'Project5.srcs/sim_1/new'
from fp_reference import evaluate as float_result
from vectors import signed, arithmetic, R, I, BRANCH, LOAD, STORE
MASK=0xffffffff
def num(s):
    s=s.strip();return int(s.split("'h")[1],16) if "'h" in s else int(s,0)
def source(f):
    code=(BASE/f'tb_{f}.v').read_text(encoding='utf-8-sig')
    init={}; ins=[]
    for op,args in re.findall(r'^\s*c\.(\w+)\((.*?)\);',code,re.M):
        if op=='prepare':continue
        a=list(map(num,args.split(',')))
        if op=='set_x':init[a[0]]=a[1]&MASK
        else:ins.append((op.replace('_','.'),a))
    return init,ins
def families():
    src=(BASE/'tb_classroom.v').read_text(encoding='utf-8-sig')
    return re.findall(r'^\s+(\w+)_test\.run;',src,re.M)
def model(name):
    init,prog=source(name);r=[init.get(i,0) for i in range(32)]
    m=bytearray(4096)
    for i,val in enumerate([0x12345678,0x80ff7f01,0x87654321],63):m[i*4:i*4+4]=val.to_bytes(4,'little')
    pc=0; steps=[]; wb=[]; mem=[]; branch=[]; jump=[]
    while pc!=4*len(prog):
        if pc%4 or not 0<=pc//4<len(prog) or len(steps)>200:raise ValueError((name,pc))
        op,p=prog[pc//4]; dst=p[0]; nex=pc+4; val=None; a=b=None; detail=''
        if op in R: a,b=r[p[1]],r[p[2]];val=arithmetic(op,a,b)
        elif op in I:
            a=r[p[1]];b=(p[2] if op in ('SRAI','SRLI','SLLI') else signed(p[2],12))&MASK
            val=arithmetic('SLTU' if op=='SLTIU' else op[:-1],a,b)
        elif op in ['LUI','AUIPC']:a=p[1];b=pc;val=(a<<12)+(pc if op=='AUIPC' else 0)
        elif op.startswith('F'):a,b=r[p[1]],r[p[2]];val=float_result(op,a,b)
        elif op in LOAD or op in STORE:
            addr=(r[p[1]]+signed(p[2],12))&MASK;sz={'B':1,'H':2,'W':4}[op[1]]
            a=addr;b=r[p[0]] if op in STORE else None
            if op in STORE:
                mask=((1<<sz)-1)<<(addr%4);m[addr:addr+sz]=b.to_bytes(4,'little')[:sz]
                mem.append((pc,1,addr,mask,b)); detail=f'{int.from_bytes(m[addr//4*4:addr//4*4+4],"little"):08x}'
            else:
                val=int.from_bytes(m[addr:addr+sz],'little',signed=not op.endswith('U'));mem.append((pc,0,addr,None,None))
        elif op in BRANCH:
            a,b=r[p[0]],r[p[1]]
            take={'BEQ':a==b,'BNE':a!=b,'BLT':signed(a)<signed(b),'BGE':signed(a)>=signed(b),'BLTU':a<b,'BGEU':a>=b}[op]
            nex=pc+p[2] if take else pc+4;branch.append((pc,int(take),nex));detail=f'{int(take)}:{nex:02x}'
        elif op in ('JAL','JALR'):
            a=pc if op=='JAL' else r[p[1]];b=p[-1];nex=(a+b)&(~1 if op=='JALR' else MASK);val=pc+4;jump.append((pc,nex))
        else:raise ValueError(op)
        if val is not None:
            val=int(val)&MASK
            if dst: r[dst]=val;wb.append((pc,dst,val))
        steps.append(dict(pc=pc,op=op,args=p,a=a,b=b,rd=dst if val is not None else None,val=val,next=nex,detail=detail))
        pc=nex
    return dict(steps=steps,wb=wb,mem=mem,branch=branch,jump=jump,regs=r,ram=[int.from_bytes(m[i*4:i*4+4],'little') for i in (63,64,65)])
def generate(out):
    bank=[]
    for fam in families():
        a=model(fam);words=[0]*128;words[0]=len(a['wb'])
        for i,(pc,rd,v) in enumerate(a['wb'],1):words[i]=pc<<48|rd<<32|v
        words[64:96]=a['regs'];words[96:99]=a['ram'];bank+=words
    Path(out).write_text(''.join(f'{w:016x}\n' for w in bank),encoding='ascii')
if __name__=='__main__': generate(sys.argv[1] if len(sys.argv)>1 else BASE/'class_expected.mem')
