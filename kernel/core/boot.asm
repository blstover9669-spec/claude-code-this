; SansasOS kernel entry and interrupt stubs (32-bit protected mode).
bits 32

MB_MAGIC equ 0x1BADB002
MB_FLAGS equ 0x00000007            ; align modules, memory map, video mode

section .multiboot
align 4
    dd MB_MAGIC, MB_FLAGS, -(MB_MAGIC + MB_FLAGS)
    dd 0, 0, 0, 0, 0
    dd 0, 1024, 768, 32            ; preferred mode; the video driver switches to portrait

section .bss
align 16
boot_stack: resb 262144
boot_stack_top:

section .text
global _start
extern kmain
_start:
    cli
    cld
    mov esp, boot_stack_top
    push 0
    popf
    sub esp, 8
    push ebx                       ; multiboot info
    push eax                       ; multiboot magic
    call kmain
.hang:
    hlt
    jmp .hang

global gdt_load
gdt_load:
    mov eax, [esp + 4]
    lgdt [eax]
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    jmp 0x08:.flush
.flush:
    ret

; Every vector lands in isr_common with {num, err} on the stack.
%macro ISR 1
isr%1:
  %if !(%1 == 8 || (%1 >= 10 && %1 <= 14) || %1 == 17 || %1 == 21 || %1 == 29 || %1 == 30)
    push dword 0
  %endif
    push dword %1
    jmp isr_common
%endmacro

%assign i 0
%rep 49
ISR i
%assign i i + 1
%endrep

extern isr_dispatch
isr_common:
    pusha
    cld
    mov ebp, esp                   ; regs_t *
    sub esp, 512
    and esp, 0xFFFFFFF0
    fxsave [esp]
    sub esp, 16
    mov [esp], ebp                 ; frame = { regs_t *, pad, fxsave[512] }
    mov eax, esp
    sub esp, 16
    mov [esp], ebp
    mov [esp + 4], eax
    call isr_dispatch              ; returns the frame to resume (maybe another thread)
    mov esp, eax
    mov ebp, [esp]
    fxrstor [esp + 16]
    mov esp, ebp
    popa
    add esp, 8
    iret

section .rodata
global isr_table
isr_table:
%assign i 0
%rep 49
    dd isr %+ i
%assign i i + 1
%endrep
