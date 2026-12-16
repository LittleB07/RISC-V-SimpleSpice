#include "spice_abi.h"
#include "params_gen.h"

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

static void small_signal(fp rb, fp ic, fp ie) {
    // gm=Ic/Vt, rpi=beta/gm, re=Vt/Ie, ro=Va/Ic (Va=0 opens this branch).
    // All topologies: Avs=Av*Ri/(Ri+Rs). The output test disconnects Rl.
    fp gm = divf(ic, image_operand(PARAM_Vt)), rpi = divf(image_operand(PARAM_beta), gm), gp = inv(rpi);
    fp ro = image_operand(PARAM_Va) ? divf(image_operand(PARAM_Va), ic) : INF;
    fp go = image_operand(PARAM_Va) ? inv(ro) : 0;
    fp beta1 = add(image_operand(PARAM_beta), ONE);
    fp zb = parallel(rb, image_operand(PARAM_Rs));
    fp av, ri, rout;
    if (PARAM_topology == CC) {
        // Collector at AC ground. Y = 1/Re + 1/Rl + go.
        // Av = (gm+gp)/(Y+gm+gp), Ri = Rb || [rpi*(1+(gm+gp)/Y)].
        fp y = add(add(inv(image_operand(PARAM_Re)), inv(image_operand(PARAM_Rl))), go);
        fp drive = add(gm, gp);
        av = divf(drive, add(y, drive));
        ri = parallel(rb, mul(rpi, add(ONE, divf(drive, y))));
        // Ro = 1/(1/Re + go + (1+beta)/(rpi+Zb)).
        rout = inv(add(add(inv(image_operand(PARAM_Re)), go), divf(beta1, add(rpi, zb))));
    } else {
        fp load = parallel(image_operand(PARAM_Rc), image_operand(PARAM_Rl));
        fp t = inv(add(ONE, mul(go, load)));
        fp zc = mul(load, t); // Rc || Rl || ro
        if (PARAM_topology == CE && PARAM_bypass_ce) {
            // Av=-gm*Zc, Ri=Rb||rpi, Ro=Rc||ro.
            av = neg(mul(gm, zc));
            ri = parallel(rb, rpi);
            rout = inv(add(inv(image_operand(PARAM_Rc)), go));
        } else {
            // Y = ge + gp + (gm+go)*t, t = 1/(1+go*(Rc||Rl)).
            fp ge = inv(image_operand(PARAM_Re));
            fp y = add(add(ge, gp), mul(add(gm, go), t));
            if (PARAM_topology == CB) {
                // Av=(gm+go)*Zc, Ri=1/Y. Output test: Ze=Re||Rs, Zb=0.
                av = mul(add(gm, go), zc);
                ri = inv(y);
                rout = collector_resistance(image_operand(PARAM_Rc), parallel(image_operand(PARAM_Re), image_operand(PARAM_Rs)), 0, rpi, beta1, go);
            } else {
                // CE: Av = Zc*(go*gp-gm*ge)/Y
                // Ri = Rb || [rpi*Y/(ge+go*t)].
                av = mul(zc, divf(sub(mul(go, gp), mul(gm, ge)), y));
                ri = parallel(rb, mul(rpi, divf(y, add(ge, mul(go, t)))));
                rout = collector_resistance(image_operand(PARAM_Rc), image_operand(PARAM_Re), zb, rpi, beta1, go);
            }
        }
    }
    OUTPUT->gm = gm;
    OUTPUT->rpi = rpi;
    OUTPUT->re = divf(image_operand(PARAM_Vt), ie);
    OUTPUT->ro = ro;
    OUTPUT->Av = av;
    OUTPUT->Ri = ri;
    OUTPUT->Ro = rout;
    OUTPUT->Avs = mul(av, divf(ri, add(ri, image_operand(PARAM_Rs))));
}

int main(void) {
    // Vth=Vcc*Rb2/(Rb1+Rb2), Rth=Rb1||Rb2.
    // In cutoff Vb=Vth, Vc=Vcc, Ve=0. In active operation:
    // Ve=Ie*Re, Vb=Ve+Vbe, Vc=Vcc-Ic*Rc, Vce=Vc-Ve.
    fp rb = parallel(image_operand(PARAM_Rb1), image_operand(PARAM_Rb2));
    fp vth = mul(image_operand(PARAM_Vcc), divf(image_operand(PARAM_Rb2), add(image_operand(PARAM_Rb1), image_operand(PARAM_Rb2))));
    fp ib = 0, ic = 0, ie = 0, vb = vth, ve = 0, vc = image_operand(PARAM_Vcc), vce = image_operand(PARAM_Vcc);
    uint32_t status = CUTOFF;
    if (ordered(vth) > ordered(image_operand(PARAM_Vbe))) {
        // Ib=(Vth-Vbe)/(Rth+(beta+1)*Re), Ic=beta*Ib, Ie=(beta+1)*Ib.
        fp beta1 = add(image_operand(PARAM_beta), ONE);
        fp bias = sub(vth, image_operand(PARAM_Vbe));
        ib = divf(bias, add(rb, mul(beta1, image_operand(PARAM_Re))));
        ic = mul(image_operand(PARAM_beta), ib);
        ie = mul(beta1, ib);
        ve = mul(ie, image_operand(PARAM_Re));
        vb = add(ve, image_operand(PARAM_Vbe));
        vc = sub(image_operand(PARAM_Vcc), mul(ic, image_operand(PARAM_Rc)));
        vce = sub(vc, ve);
        status = ACTIVE;
        if (ordered(vce) <= ordered(VCESAT)) {
            // Saturated constant-drop model. Solve Ie=Ib+Ic using
            // Vb=Ve+Vbe and Vc=Ve+0.2. Rc>0 for reachable saturation.
            fp head = sub(image_operand(PARAM_Vcc), VCESAT);
            ve = divf(add(divf(bias, rb), divf(head, image_operand(PARAM_Rc))),
                      add(add(inv(rb), inv(image_operand(PARAM_Rc))), inv(image_operand(PARAM_Re))));
            ib = divf(sub(bias, ve), rb);
            ic = divf(sub(head, ve), image_operand(PARAM_Rc));
            ie = divf(ve, image_operand(PARAM_Re));
            vb = add(ve, image_operand(PARAM_Vbe));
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
        small_signal(rb, ic, ie);
    else {
        OUTPUT->gm = OUTPUT->rpi = OUTPUT->re = OUTPUT->ro = INVALID_FP;
        OUTPUT->Av = OUTPUT->Avs = OUTPUT->Ri = OUTPUT->Ro = INVALID_FP;
    }
    OUTPUT->magic = MAGIC;
    OUTPUT->signature = INPUT->nonce ^ status ^ OUTPUT->Av ^ OUTPUT->Ri ^ OUTPUT->Ro ^ MAGIC;
    DONE = DONE_VALUE;
    return 0;
}
