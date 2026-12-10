#pragma once
#include <stdint.h>
typedef uint32_t fp;
#define FP_OP(name, funct7)                                                                        \
    static inline fp name(fp a, fp b) {                                                            \
        fp r;                                                                                      \
        __asm__ volatile(".insn r 0x53, 0, " #funct7 ", %0, %1, %2" : "=r"(r) : "r"(a), "r"(b));            \
        return r;                                                                                  \
    }
FP_OP(fp_add, 0)
FP_OP(fp_sub, 4)
FP_OP(fp_mul, 8)
FP_OP(fp_div, 12)
#undef FP_OP
#define ONE 0x3f800000u
#define INF 0x7f800000u
#define INVALID_FP 0x7fc00000u
static inline fp neg(fp x) { return x ^ 0x80000000u; }
// Monotone integer key for finite IEEE values, normalizing signed zero.
static inline uint32_t ordered(fp x) {
    if (!(x & 0x7fffffffu))
        x = 0;
    return x & 0x80000000u ? ~x : x ^ 0x80000000u;
}
static inline fp inv(fp r) { return fp_div(ONE, r); }
static inline fp parallel(fp a, fp b) { return fp_div(fp_mul(a, b), fp_add(a, b)); }
