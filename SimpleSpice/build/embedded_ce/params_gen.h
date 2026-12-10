#pragma once
#define PARAM_topology 0x00000000u
#define PARAM_bypass_ce 0x00000001u
#define PARAM_Vcc 0x41100000u
#define PARAM_Rb1 0x475ac000u
#define PARAM_Rb2 0x463b8000u
#define PARAM_Rc 0x454e4000u
#define PARAM_Re 0x447a0000u
#define PARAM_Rl 0x461c4000u
#define PARAM_Rs 0x44160000u
#define PARAM_beta 0x42f00000u
#define PARAM_Vbe 0x3f333333u
#define PARAM_Vt 0x3cd4fdf4u
#define PARAM_Va 0x42a00000u

static inline fp image_operand(fp value) {
    __asm__ volatile ("" : "+r"(value));
    return value;
}
