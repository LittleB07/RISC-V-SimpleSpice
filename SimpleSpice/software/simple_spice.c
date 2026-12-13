#include "spice_abi.h"

#define add fp_add
#define sub fp_sub
#define mul fp_mul
#define divf fp_div
#define VCESAT 0x3e4ccccdu // 0.2 V

// Collector test current with load removed and source shorted.
// Zb is the base termination, Ze the emitter termination.
// Go_eff = go*(1+Ze/(Zb+rpi))/(1+Ze*go + (1+beta)*Ze/(Zb+rpi)).
static fp collector_resistance(fp Rc, fp Ze, fp Zb, fp rpi, fp beta1, fp go) {
    fp z = divf(Ze, add(rpi, Zb));
    fp feedback = add(add(ONE, mul(Ze, go)), mul(beta1, z));
    fp gout = divf(mul(go, add(ONE, z)), feedback);
    return inv(add(inv(Rc), gout));
}

static void small_signal(const volatile Inputs *p, fp rb, fp ic, fp ie) {
    // gm=Ic/Vt, rpi=beta/gm, re=Vt/Ie, ro=Va/Ic (Va=0 opens this branch).
    // All topologies: Avs=Av*Ri/(Ri+Rs). The output test disconnects Rl.
    fp gm = divf(ic, p->Vt), rpi = divf(p->beta, gm), gp = inv(rpi);
    fp ro = p->Va ? divf(p->Va, ic) : INF;
    fp go = p->Va ? inv(ro) : 0;
    fp beta1 = add(p->beta, ONE);
    fp zb = parallel(rb, p->Rs);
    fp av, ri, rout;
    if (p->topology == CC) {
        // Collector at AC ground. Y = 1/Re + 1/Rl + go.
        // Av = (gm+gp)/(Y+gm+gp), Ri = Rb || [rpi*(1+(gm+gp)/Y)].
        fp y = add(add(inv(p->Re), inv(p->Rl)), go);
        fp drive = add(gm, gp);
        av = divf(drive, add(y, drive));
        ri = parallel(rb, mul(rpi, add(ONE, divf(drive, y))));
        // Ro = 1/(1/Re + go + (1+beta)/(rpi+Zb)).
        rout = inv(add(add(inv(p->Re), go), divf(beta1, add(rpi, zb))));
    } else {
        fp load = parallel(p->Rc, p->Rl);
        fp t = inv(add(ONE, mul(go, load)));
        fp zc = mul(load, t); // Rc || Rl || ro
        if (p->topology == CE && p->bypass_ce) {
            // Av=-gm*Zc, Ri=Rb||rpi, Ro=Rc||ro.
            av = neg(mul(gm, zc));
            ri = parallel(rb, rpi);
            rout = inv(add(inv(p->Rc), go));
        } else {
            // Y = ge + gp + (gm+go)*t, t = 1/(1+go*(Rc||Rl)).
            fp ge = inv(p->Re);
            fp y = add(add(ge, gp), mul(add(gm, go), t));
            if (p->topology == CB) {
                // Av=(gm+go)*Zc, Ri=1/Y. Output test: Ze=Re||Rs, Zb=0.
                av = mul(add(gm, go), zc);
                ri = inv(y);
                rout = collector_resistance(p->Rc, parallel(p->Re, p->Rs), 0, rpi, beta1, go);
            } else {
                // CE: Av = Zc*(go*gp-gm*ge)/Y
                // Ri = Rb || [rpi*Y/(ge+go*t)].
                av = mul(zc, divf(sub(mul(go, gp), mul(gm, ge)), y));
                ri = parallel(rb, mul(rpi, divf(y, add(ge, mul(go, t)))));
                rout = collector_resistance(p->Rc, p->Re, zb, rpi, beta1, go);
            }
        }
    }
    OUTPUT->gm = gm;
    OUTPUT->rpi = rpi;
    OUTPUT->re = divf(p->Vt, ie);
    OUTPUT->ro = ro;
    OUTPUT->Av = av;
    OUTPUT->Ri = ri;
    OUTPUT->Ro = rout;
    OUTPUT->Avs = mul(av, divf(ri, add(ri, p->Rs)));
}

int main(void) {
    // Vth=Vcc*Rb2/(Rb1+Rb2), Rth=Rb1||Rb2.
    // In cutoff Vb=Vth, Vc=Vcc, Ve=0. In active operation:
    // Ve=Ie*Re, Vb=Ve+Vbe, Vc=Vcc-Ic*Rc, Vce=Vc-Ve.
    const volatile Inputs *p = INPUT;
    fp rb = parallel(p->Rb1, p->Rb2);
    fp vth = mul(p->Vcc, divf(p->Rb2, add(p->Rb1, p->Rb2)));
    fp ib = 0, ic = 0, ie = 0, vb = vth, ve = 0, vc = p->Vcc, vce = p->Vcc;
    uint32_t status = CUTOFF;
    if (ordered(vth) > ordered(p->Vbe)) {
        // Ib=(Vth-Vbe)/(Rth+(beta+1)*Re), Ic=beta*Ib, Ie=(beta+1)*Ib.
        fp beta1 = add(p->beta, ONE);
        fp bias = sub(vth, p->Vbe);
        ib = divf(bias, add(rb, mul(beta1, p->Re)));
        ic = mul(p->beta, ib);
        ie = mul(beta1, ib);
        ve = mul(ie, p->Re);
        vb = add(ve, p->Vbe);
        vc = sub(p->Vcc, mul(ic, p->Rc));
        vce = sub(vc, ve);
        status = ACTIVE;
        if (ordered(vce) <= ordered(VCESAT)) {
            // Saturated constant-drop model. Solve Ie=Ib+Ic using
            // Vb=Ve+Vbe and Vc=Ve+0.2. Rc>0 for reachable saturation.
            fp head = sub(p->Vcc, VCESAT);
            ve = divf(add(divf(bias, rb), divf(head, p->Rc)),
                      add(add(inv(rb), inv(p->Rc)), inv(p->Re)));
            ib = divf(sub(bias, ve), rb);
            ic = divf(sub(head, ve), p->Rc);
            ie = divf(ve, p->Re);
            vb = add(ve, p->Vbe);
            vc = add(ve, VCESAT);
            vce = VCESAT;
            status = SATURATION;
        }
    }
    OUTPUT->status = status;
    OUTPUT->Vth = vth;
    OUTPUT->Rth = rb;
    OUTPUT->Ib = ib;
    OUTPUT->Ic = ic;
    OUTPUT->Ie = ie;
    OUTPUT->Vb = vb;
    OUTPUT->Ve = ve;
    OUTPUT->Vc = vc;
    OUTPUT->Vce = vce;
    if (status == ACTIVE)
        small_signal(p, rb, ic, ie);
    else {
        OUTPUT->gm = OUTPUT->rpi = OUTPUT->re = OUTPUT->ro = INVALID_FP;
        OUTPUT->Av = OUTPUT->Avs = OUTPUT->Ri = OUTPUT->Ro = INVALID_FP;
    }
    OUTPUT->magic = MAGIC;
    OUTPUT->signature = p->nonce ^ status ^ OUTPUT->Av ^ OUTPUT->Ri ^ OUTPUT->Ro ^ MAGIC;
    DONE = 0x600d;
    return 0;
}
