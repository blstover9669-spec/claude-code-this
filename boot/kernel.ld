/* SansasOS kernel image layout: a flat 32-bit ELF loaded at 1 MiB. */
ENTRY(_start)
SECTIONS {
    . = 0x100000;
    _kernel_start = .;
    .boot   : { KEEP(*(.multiboot)) }
    .text   : ALIGN(4096) { *(.text .text.*) }
    .rodata : ALIGN(4096) { *(.rodata .rodata.*) *(.eh_frame*) }
    .data   : ALIGN(4096) { *(.data .data.*) }
    .bss    : ALIGN(4096) { *(COMMON) *(.bss .bss.*) }
    _kernel_end = .;
    /DISCARD/ : { *(.comment) *(.note*) }
}
