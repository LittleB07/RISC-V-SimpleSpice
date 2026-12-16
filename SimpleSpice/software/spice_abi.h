#pragma once
#include <stddef.h>
#include "fp_zfinx.h"
enum { CE, CB, CC };
enum { ACTIVE, CUTOFF, SATURATION };
enum { MAGIC = 0x53504345 };
typedef struct {
    uint32_t reserved[13];  // 0x100..0x133 reserved by the UART bridge
    uint32_t nonce;
} Inputs;
typedef struct {
    uint32_t status;
    fp Vth, Rth, Ib, Ic, Ie, Vb, Ve, Vc, Vce;
    fp gm, rpi, re, ro, Av, Avs, Ri, Ro;
    uint32_t magic;
    uint32_t signature;
} Outputs;
enum { INPUT_ADDR = 0x100, OUTPUT_ADDR = 0x200, DONE_ADDR = 0x14, DONE_VALUE = 0x600D };
#define INPUT ((volatile const Inputs *)INPUT_ADDR)
#define OUTPUT ((volatile Outputs *)OUTPUT_ADDR)
#define DONE (*(volatile uint32_t *)DONE_ADDR)

_Static_assert(sizeof(Inputs) == 56 && offsetof(Inputs, nonce) == 0x34 &&
               INPUT_ADDR + offsetof(Inputs, nonce) == 0x134, "nonce address");
_Static_assert(OUTPUT_ADDR == 0x200 && sizeof(Outputs) == 80 &&
               OUTPUT_ADDR + offsetof(Outputs, signature) == 0x24C, "output range");
_Static_assert(offsetof(Outputs, Av) == 14 * 4 && offsetof(Outputs, Ri) == 16 * 4 &&
               offsetof(Outputs, Ro) == 17 * 4 && offsetof(Outputs, magic) == 18 * 4,
               "display and signature layout");
_Static_assert(DONE_ADDR == 0x14 && DONE_VALUE == 0x600D, "completion handshake");
