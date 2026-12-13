"""Check hazards in each directed trace without using DUT results as a reference."""
def inspect_pipeline(obs, spec):
    from reference import LOAD, R, I
    pipes = obs['PIPE']
    at = {p['t']:p for p in pipes}
    events = []
    def require(ok, category, p):
        if not ok:
            raise ValueError(f"{category} at {p['t']} ns: {p}")
    for p,q in zip(pipes,pipes[1:]):
        require(q['t']-p['t']==10, 'sample interval', p)
        if p['waitE']:
            require(p['holdF']==p['holdD']==p['holdE']==1 and
                    all(p[k]==q[k] for k in ('pcF','d','e','pc')), 'multi-cycle hold', p)
        if p['lu']:
            require(p['holdF']==p['holdD']==p['killE']==1 and not p['holdE']
                    and p['pcF']==q['pcF'] and p['d']==q['d'] and q['e']==0,
                    'load interlock', p)
            events.append(dict(kind='load_hold',t=p['t'],pc=p['pc']))
        if p['killD'] and p['e']!=0x0000006f:
            require(p['killE'] and q['e']==0 and q['d']==0, 'flush', p)
            events.append(dict(kind='flush',t=p['t'],pc=p['pc']))
    steps = spec['steps']
    for i,(s,e) in enumerate(zip(steps,obs['EXEC'])):
        p=at[e['t']]
        if s['op'] in ('JAL','JALR') or s['op'].startswith('B'):
            if p['killD']:
                require(at[p['t']+10]['pcF']==s['next'], 'redirect PC', p)
        if s['op'] in ('MUL','MULH','MULHSU','MULHU','DIV','DIVU','REM','REMU') or s['op'].startswith('F'):
            waiting=[q for q in pipes if q['pc']==s['pc'] and q['waitE'] and q['e']==e['ins']]
            require(waiting and waiting[-1]['t']+10==e['t'] and not p['holdE'], 'resume', p)
            events.append(dict(kind='resume',op=s['op'],pc=s['pc'],t=e['t'],cycles=len(waiting)))
        if not i or s['op'] not in (R.keys() | I.keys()):continue
        prev=steps[i-1]
        if not prev['rd'] or s['args'][1]!=prev['rd']:continue
        load=prev['op'] in LOAD
        if load:require(at[obs['EXEC'][i-1]['t']]['lu'], 'load dependency', p)
        require(p['fwda']==(1 if load else 2) and p['a']==s['a']==prev['val'], 'forwarding', p)
        events.append(dict(kind='forward',t=p['t'],pc=s['pc'],src=prev['op'],dst=s['op'],value=p['a'],selector=p['fwda']))
    return events
