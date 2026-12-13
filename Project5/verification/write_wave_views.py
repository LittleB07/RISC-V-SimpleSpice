from pathlib import Path
import json,sys,xml.etree.ElementTree as X
C=Path.cwd(); (C/'views').mkdir(exist_ok=True)
selection=sys.argv[1] if len(sys.argv)>1 else 'all'
g=json.loads((C/'observed.json').read_text())
defs={
 'word':'insnF insnD insnM address storeDataM loadDataM stallD flushE x5',
 'byte':'insnF insnM address lanes storeDataM memory_word loadDataM',
 'half':'insnF insnM address lanes storeDataM memory_word loadDataM',
 'addsub':'insnF insnE fwdAE aE bE aluE x0',
 'logic':'insnF insnE aE bE aluE',
 'shift':'insnF insnE aE shiftE aluE',
 'compare':'insnF insnE aE bE aluE',
 'upper':'insnF insnE pc_ex immE upperE',
 'branch_eq':'insnF insnE aE cmpBE taken target flushD',
 'branch_signed':'insnF insnE aE cmpBE taken target flushD',
 'branch_unsigned':'insnF insnE aE cmpBE taken target flushD',
 'jump':'insnF insnE pc_ex target flushD insnW result',
 'mul':'insnF insnE mulHi mulLo wait_ex aluE x10',
 'div_issue':'insnF insnD insnE aE bE wait_ex stallD',
 'fdiv_issue':'insnF insnD insnE aE cmpBE fp_start wait_ex',
 'div':'insnF insnE divQ divRem wait_ex wbReg wbValue x10',
 'fadd':'insnF insnE expDiff roundUp wait_ex fp_done addOut x10',
 'fsub':'insnF insnE aE cmpBE expDiff fp_done addOut x10',
 'fmul':'insnF insnE aE cmpBE mantProd wait_ex fp_done mulOut x10',
 'fdiv':'insnF insnE aE cmpBE fpRem wait_ex fp_done divOut x10'}

plan={}
for key,st in defs.items():
 f='branch' if key.startswith('branch') else key.split('_')[0]
 if f not in g:continue
 d=g[f]
 if f=='branch':
  i=['branch_eq','branch_signed','branch_unsigned'].index(key); pcs=[x['pc'] for x in d['BR'][4*i:4*i+4]]
 elif f=='jump':pcs=[x['pc'] for x in d['JUMP']]
 else:pcs=[x['pc'] for x in d['EXEC']]
 exe=[x for x in d['EXEC'] if x['pc'] in pcs]
 fetch=[x for x in d['FETCH'] if x['pc']==pcs[0] and x['t']<=exe[0]['t']]
 lo=max(0,fetch[-1]['t']-10)
 # A stalled first instruction can remain in execute for many cycles. Its earliest fetch gives the full operation.
 if f!='branch':lo=max(0,fetch[0]['t']-10)
 lo=max(0,lo-6)
 if key.endswith('_issue'):hi=exe[0]['t']-len([x for x in d['WAIT'] if x['pc']==0])*10+42
 elif f=='branch':hi=exe[-1]['t']+4
 elif f in ('mul','div','fadd','fsub','fmul','fdiv'):
  hi=d['WB'][-1]['t']+{'div':185,'fdiv':35}.get(f,17)
 elif f in ('word','jump'):hi=max(x['t'] for x in d['WB'] if x['pc'] in pcs)+8
 elif f in ('byte','half'):hi=d['MEM'][-1]['t']+8
 else:hi=exe[-1]['t']+8
 cursor=(next(x['t'] for x in d['MEM'] if x['wr']) if f in ('word','byte','half') else exe[1]['t'] if f=='addsub' else exe[-1]['t'])-1
 if key.endswith('_issue'):cursor=hi-35
 sig=st.split();plan[key]=dict(f=f,lo=lo,hi=hi,cursor=cursor,signals=sig,pcs=pcs)
 r=X.Element('wave_config');X.SubElement(r,'wave_state');db=X.SubElement(X.SubElement(r,'db_ref_list'),'db_ref',path='../course.wdb',id='1');X.SubElement(X.SubElement(db,'top_modules'),'top_module',name='tb_classroom' if selection=='all' else 'tb_'+f)
 z=X.SubElement(r,'zoom_setting')
 for k,value in [('ZoomStartTime',lo),('ZoomEndTime',hi),('Cursor1Time',cursor)]:X.SubElement(z,k,time=f'{value*10**6}fs')
 c=X.SubElement(r,'column_width_setting');X.SubElement(c,'NameColumnWidth',column_width='191');X.SubElement(c,'ValueColumnWidth',column_width='119');X.SubElement(r,'WVObjectSize',size=str(len(sig)))
 for s in sig:
  bits={'fp_start':1,'fwdAE':2,'wbReg':5,'flushD':1,'flushE':1,'stallD':1,'store':1,'roundUp':1,'fp_done':1,'wait_ex':1,'taken':1,'lanes':4,'shiftE':5,'expDiff':8,'mantProd':48,'fpRem':24}.get(s,32)
  el=X.SubElement(r,'wvobject',fp_name=f'/tb_classroom/{f}_test/c/{s}' if selection=='all' else f'/tb_{f}/c/{s}',type='logic' if bits==1 else 'array')
  for a,b in [('ElementShortName',s),('ObjectShortName',s),('Radix','HEXRADIX' if bits!=1 else 'BINRADIX')]:X.SubElement(el,'obj_property',name=a).text=b
 (C/'views'/(key+'.wcfg')).write_bytes(X.tostring(r,encoding='utf-8',xml_declaration=True))
(C/'views.json').write_text(json.dumps(plan,indent=2),encoding='utf8')
print(len(plan),'native views')


first=next(iter(plan)); (C/'open.tcl').write_text('''set course_dir [file normalize [file dirname [info script]]]
open_wave_database [file join $course_dir course.wdb]
proc class_wave {name} {
 global course_dir
 if {![regexp {^[a-z_]+$} $name]} {error "Invalid view name"}
 set f [file join $course_dir views $name.wcfg]
 if {![file exists $f]} {error "View not found"}
 open_wave_config $f
}
class_wave '''+first+'\n',encoding='utf8')
