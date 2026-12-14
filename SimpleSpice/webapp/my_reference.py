# 组态编号 topology（见 spice_abi.h）：0 = 共射（CE），1 = 共基（CB），2 = 共集（CC）。
# 旁路开关 bypass_ce：仅在 CE 时生效，为真表示发射极电容 CE 将 E 交流接地。
# 输入参数（字典 p 的键名）：Vcc, Rb1, Rb2, Rc, Re, Rl, Rs, beta, Vbe, Vt, Va。
# 固定常数：饱和压降 Vce(sat) = 0.2 V。
# 工作区状态：ACTIVE、CUTOFF、SATURATION；仅 ACTIVE 计算交流量，其余状态交流输出为 None。
import math
def parallel (a,b):
    #计算两个电阻并联的等效电阻
    if a == 0 or b == 0:
        return 0.0
    return 1/(1/a + 1/b)

def compute_bjt_dc(p):
    rth = parallel(p['Rb1'], p['Rb2'])
    vth = p['Vcc'] * p['Rb2'] / (p['Rb1'] + p['Rb2'])

    if vth <= p['Vbe']:
        # 截止区
        return {
            'state': 'CUTOFF',
            'Vth': vth, 'Rth': rth,
            'Ib': 0.0, 'Ic': 0.0, 'Ie': 0.0,
            'Vb': vth, 'Ve': 0.0, 'Vc': p['Vcc'], 'Vce': p['Vcc'],
        }

    else:
        # 计算基极电流（放大区试算）
        ib = (vth - p['Vbe']) / (rth + (p['beta'] + 1) * p['Re'])
        ic = p['beta'] * ib
        ie = (p['beta'] + 1) * ib
        ve = ie * p['Re']
        vb = ve + p['Vbe']
        vc = p['Vcc'] - ic * p['Rc']
        vce = vc - ve

        if vce <= 0.2:
            # 饱和区
            vce = 0.2
            ve = ((vth - p['Vbe']) / rth + (p['Vcc'] - 0.2) / p['Rc']) / (1 / rth + 1 / p['Rc'] + 1 / p['Re'])
            vb = ve + p['Vbe']
            vc = ve + 0.2
            ib = (vth - vb) / rth
            ic = (p['Vcc'] - vc) / p['Rc']
            ie = ic + ib
            return {
                'state': 'SATURATION',
                'Vth': vth, 'Rth': rth,
                'Ib': ib, 'Ic': ic, 'Ie': ie,
                'Vb': vb, 'Ve': ve, 'Vc': vc, 'Vce': vce,
            }
        else:
            # 放大区
            return {
                'state': 'ACTIVE',
                'Vth': vth, 'Rth': rth,
                'Ib': ib, 'Ic': ic, 'Ie': ie,
                'Vb': vb, 'Ve': ve, 'Vc': vc, 'Vce': vce,
            }

def compute_bjt_ac(p, dc):
    if dc['state'] != 'ACTIVE':
        return {
            'gm': None, 'rpi': None, 're': None, 'ro': None,
            'Av': None, 'Avs': None, 'Ri': None, 'Ro': None,
        }

    # 计算交流参数
    rth = dc['Rth']
    ic = dc['Ic']
    ie = dc['Ie']
    gm = ic / p['Vt']
    rpi = p['beta'] / gm
    ro = p['Va'] / ic if p['Va'] else math.inf
    re = p['Vt'] / ie
    gp = 1 / rpi
    go = 1 / ro
    beta1 = p['beta'] + 1
    zb = parallel(rth, p['Rs'])

    if p['topology'] == 2:  # 共集
        y = 1 / p['Re'] + 1 / p['Rl'] + go
        drive = gm + gp
        Av = drive / (y + drive)
        Ri = parallel(rth, rpi * (1 + drive / y))
        Ro = 1 / (1 / p['Re'] + go + beta1 / (rpi + zb))
    elif p['topology'] == 0 and p['bypass_ce']:  # 共射（带旁路）
        load = parallel(p['Rc'], p['Rl'])
        zc = load / (1 + go * load)
        Av = -gm * zc
        Ri = parallel(rth, rpi)
        Ro = 1 / (1 / p['Rc'] + go)
    else:
        load = parallel(p['Rc'], p['Rl'])
        t = 1 / (1 + go * load)
        zc = load * t
        ge = 1 / p['Re']
        y = ge + gp + (gm + go) * t
        if p['topology'] == 1:  # 共基
            Av = (gm + go) * zc
            Ri = 1 / y
            ze = parallel(p['Re'], p['Rs'])
            z = ze / rpi
            gout = go * (1 + z) / (1 + ze * go + beta1 * z)
            Ro = 1 / (1 / p['Rc'] + gout)
        else:  # 共射（无旁路）
            Av = zc * (go * gp - gm * ge) / y
            Ri = parallel(rth, rpi * y / (ge + go * t))
            ze = p['Re']
            z = ze / (rpi + zb)
            gout = go * (1 + z) / (1 + ze * go + beta1 * z)
            Ro = 1 / (1 / p['Rc'] + gout)

    Avs = Av * Ri / (Ri + p['Rs'])
    return {
        'gm': gm, 'rpi': rpi, 're': re, 'ro': ro,
        'Av': Av, 'Avs': Avs, 'Ri': Ri, 'Ro': Ro,
    }

DC = 'Vth Rth Ib Ic Ie Vb Ve Vc Vce'.split()
AC = 'gm rpi re ro Av Avs Ri Ro'.split()
STATES = ['ACTIVE', 'CUTOFF', 'SATURATION']

def reference(p):
    dc = compute_bjt_dc(p)
    ac = compute_bjt_ac(p, dc)
    status = dc.pop('state')
    return status, {**dc, **ac}
