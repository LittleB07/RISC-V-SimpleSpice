int main(void)
{
    // 使用 volatile，让 CPU 在运行时读取两个操作数。
    volatile unsigned int a = 6;
    volatile unsigned int b = 7;
    unsigned int result = a * b;

    // 板级顶层从字节地址 8 取得数码管显示值。
    *(volatile unsigned int *)8u = result;
    // 向字节地址 20 写入完成标志，点亮 LED0。
    *(volatile unsigned int *)20u = 0x600Du;
    return 0;
}
