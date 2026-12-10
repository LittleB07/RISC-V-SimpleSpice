ENTRY(_start)
SECTIONS {
    . = 0;
    .text : { KEEP(*(.text.start)) *(.text .text.*) }
    .unsupported : { *(.rodata* .srodata* .data* .sdata* .bss* .sbss* COMMON) }
    ASSERT(SIZEOF(.unsupported) == 0, "Harvard memory requires runtime constants in instructions")
    ASSERT(SIZEOF(.text) <= 4096, "Instruction memory overflow")
}
