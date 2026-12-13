#pragma once
#include "fp_zfinx.h"
enum { CE, CB, CC };
enum { ACTIVE, CUTOFF, SATURATION };
enum { MAGIC = 0x53504345 };
typedef struct {
    uint32_t topology, bypass_ce;
    fp Vcc, Rb1, Rb2, Rc, Re, Rl, Rs, beta, Vbe, Vt, Va;
    uint32_t nonce;
} Inputs;
typedef struct {
    uint32_t status;
    fp Vth, Rth, Ib, Ic, Ie, Vb, Ve, Vc, Vce;
    fp gm, rpi, re, ro, Av, Avs, Ri, Ro;
    uint32_t magic;
    uint32_t signature;
} Outputs;
_Static_assert(sizeof(Inputs) == 56 && sizeof(Outputs) == 80, "ABI word count");
#define INPUT ((volatile const Inputs *)0x100)
#define OUTPUT ((volatile Outputs *)0x200)
#define DONE (*(volatile uint32_t *)0x14)
