"""Float64 reference: terminal currents from an independent three-node KCL system."""
import math

def solve_nodes(matrix, fixed, current):
    """Eliminate specified node voltages, then solve KCL with partial pivoting."""
    free = [i for i in range(3) if i not in fixed]
    rows = [[matrix[i][j] for j in free] +
            [current[i] - sum(matrix[i][j]*v for j,v in fixed.items())]
            for i in free]
    for k in range(len(free)):
        pivot = max(range(k,len(free)), key=lambda i: abs(rows[i][k]))
        rows[k], rows[pivot] = rows[pivot], rows[k]
        scale = rows[k][k]
        rows[k] = [a/scale for a in rows[k]]
        for i in range(len(free)):
            if i != k:
                factor = rows[i][k]
                rows[i] = [a-factor*b for a,b in zip(rows[i],rows[k])]
    volts = dict(fixed)
    volts.update((node,row[-1]) for node,row in zip(free,rows))
    return [volts[i] for i in range(3)]

def ports(p, gm, rpi, ro, rb):
    # Node order B, C, E. Controlled current gm*(Vb-Ve) flows C -> E.
    gp, go = 1/rpi, 1/ro
    matrix = [[gp+1/rb, 0, -gp],
              [gm, go, -gm-go],
              [-gm-gp, -go, gm+gp+go+1/p['Re']]]
    topology = p['topology']
    vin = 2 if topology == 1 else 0
    out = 2 if topology == 2 else 1
    fixed = {}
    if topology == 2:
        fixed[1] = 0.0
    else:
        matrix[1][1] += 1/p['Rc']
    if topology == 1:
        fixed[0] = 0.0
    if topology == 0 and p['bypass_ce']:
        fixed[2] = 0.0
    loaded = [r.copy() for r in matrix]
    loaded[out][out] += 1/p['Rl']
    volts = solve_nodes(loaded, {**fixed,vin:1.0}, [0,0,0])
    ri = 1/sum(a*v for a,v in zip(loaded[vin],volts))
    if p['Rs']:
        matrix[vin][vin] += 1/p['Rs']
    else:
        fixed[vin] = 0.0
    test = [0,0,0]
    test[out] = 1.0
    rout = solve_nodes(matrix,fixed,test)[out]
    av = volts[out]
    return dict(Av=av, Ri=ri, Ro=rout, Avs=av*ri/(ri+p['Rs']))

DC = 'Vth Rth Ib Ic Ie Vb Ve Vc Vce'.split()
AC = 'gm rpi re ro Av Avs Ri Ro'.split()
STATES = ['ACTIVE', 'CUTOFF', 'SATURATION']

def reference(p):
    vcc, vbe, rc, re, beta = [p[k] for k in ('Vcc','Vbe','Rc','Re','beta')]
    rb = 1/(1/p['Rb1']+1/p['Rb2'])
    vth = vcc*rb/p['Rb1']
    ib = max(0.0,(vth-vbe)/(rb+(beta+1)*re))
    ic, ie = beta*ib, (beta+1)*ib
    ve, vc = ie*re, vcc-ic*rc
    vb, vce = vth-ib*rb, vc-ve
    status = 'CUTOFF' if not ib else 'ACTIVE'
    if ib and vce <= 0.2:
        status = 'SATURATION'
        ve = ((vcc-.2)/rc+(vth-vbe)/rb)/(1/re+1/rc+1/rb)
        vb, vc, vce = ve+vbe, ve+.2, .2
        ib, ic, ie = (vth-vb)/rb, (vcc-vc)/rc, ve/re
    result = dict(zip(DC, [vth,rb,ib,ic,ie,vb,ve,vc,vce]))
    result.update(dict.fromkeys(AC))
    if status == 'ACTIVE':
        gm = ic/p['Vt']
        rpi = beta/gm
        ro = p['Va']/ic if p['Va'] else math.inf
        result.update(gm=gm, rpi=rpi, ro=ro, re=p['Vt']/ie)
        result.update(ports(p,gm,rpi,ro,rb))
    return status, result
