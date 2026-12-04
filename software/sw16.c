#include <stdint.h>

/* Row-major 16x16 matrices, arithmetic modulo 2^32.
   A, B, C and the scratch space must occupy disjoint storage. */
enum { N = 16, H = 8 };
typedef uint32_t word;
typedef struct { word x[H * H], y[H * H]; } sw_workspace;

static void combine(word *dst, int ds, const word *a, int as,
                    const word *b, int bs, int subtract)
{
    for (int i = 0; i < H; ++i)
        for (int j = 0; j < H; ++j) {
            word u = a[i * as + j], v = b[i * bs + j];
            dst[i * ds + j] = subtract ? u - v : u + v;
        }
}

/* mode 0 writes AB, +1 adds AB to dst, -1 subtracts AB from dst. */
static void mul8(word *dst, const word *a, int as,
                 const word *b, int bs, int mode)
{
    for (int i = 0; i < H; ++i)
        for (int j = 0; j < H; ++j) {
            word sum = 0;
            for (int k = 0; k < H; ++k)
                sum += a[i * as + k] * b[k * bs + j];
            word *out = &dst[i * N + j];
            if (mode == 0) *out = sum;
            else if (mode > 0) *out += sum;
            else *out -= sum;
        }
}

void sw16(const word a[N * N], const word b[N * N],
          word c[N * N], sw_workspace *work)
{
    const word *a12 = a + H, *a21 = a + H * N, *a22 = a21 + H;
    const word *b12 = b + H, *b21 = b + H * N, *b22 = b21 + H;
    word *c12 = c + H, *c21 = c + H * N, *c22 = c21 + H;
    word *x = work->x, *y = work->y;

    combine(x, H, a, N, a21, N, 1);      /* S3 = A11 - A21 */
    combine(y, H, b22, N, b12, N, 1);    /* T3 = B22 - B12 */
    mul8(c21, x, H, y, H, 0);            /* P7 */

    combine(x, H, a21, N, a22, N, 0);    /* S1 = A21 + A22 */
    combine(y, H, b12, N, b, N, 1);      /* T1 = B12 - B11 */
    mul8(c22, x, H, y, H, 0);            /* P5 */

    combine(x, H, x, H, a, N, 1);        /* S2 = S1 - A11 */
    combine(y, H, b22, N, y, H, 1);      /* T2 = B22 - T1 */
    mul8(c12, x, H, y, H, 0);            /* P6 */

    combine(x, H, a12, N, x, H, 1);      /* S4 = A12 - S2 */
    combine(y, H, y, H, b21, N, 1);      /* T4 = T2 - B21 */
    mul8(c, a, N, b, N, 0);              /* P1 */

    combine(c12, N, c12, N, c, N, 0);    /* U2 = P6 + P1 */
    combine(c21, N, c21, N, c12, N, 0);  /* U3 = P7 + U2 */
    combine(c12, N, c12, N, c22, N, 0);  /* U4 = U2 + P5 */
    combine(c22, N, c22, N, c21, N, 0);  /* C22 = P5 + U3 */
    mul8(c12, x, H, b22, N, 1);          /* C12 = U4 + P3 */
    mul8(c21, a22, N, y, H, -1);         /* C21 = U3 - P4 */
    mul8(c, a12, N, b21, N, 1);          /* C11 = P1 + P2 */
}

static word dot16(const word *row, const word *col)
{
    word sum = 0;
    for (int k = 0; k < N; ++k) sum += row[k] * col[k * N];
    return sum;
}

void naive16(const word a[N * N], const word b[N * N], word c[N * N])
{
    for (int i = 0; i < N; ++i)
        for (int j = 0; j < N; ++j)
            c[i * N + j] = dot16(a + i * N, b + j);
}

#ifndef SW16_NO_MAIN
int main(void)
{
    word *a = (word *)0x020;
    word *b = (word *)0x420;
    word *c = (word *)0x820;
    sw_workspace *work = (sw_workspace *)0xC20;

    volatile word *result = (volatile word *)0x08;
    volatile word *done   = (volatile word *)0x14;

    word state = 1;
    for (int i = 0; i < N * N; ++i) {
        state = state * 1664525u + 1013904223u;
        a[i] = (state >> 24) - 128u;
        state = state * 1664525u + 1013904223u;
        b[i] = (state >> 24) - 128u;
    }

    sw16(a, b, c, work);

    word status = 1;
    for (int i = 0; i < N; ++i)
        for (int j = 0; j < N; ++j)
            if (c[i * N + j] != dot16(a + i * N, b + j))
                status = 2;

    *result = status;   // 1 表示全部正确，2 表示有结果不一致
    *done = 0x600du;    // 通知 top.v 运算结束
    return 0;
}
#endif