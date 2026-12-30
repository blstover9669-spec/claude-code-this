; SansasOS kernel entry and interrupt stubs (32-bit protected mode).
bits 32

MB_MAGIC equ 0x1BADB002
MB_FLAGS equ 0x00000003            ; align modules, memory map; the kernel sets the phone-shaped screen itself

section .multiboot
align 4
    dd MB_MAGIC, MB_FLAGS, -(MB_MAGIC + MB_FLAGS)

section .bss
align 16
global boot_stack, boot_stack_top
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

; void bios_int10(rm_t *r): run a video BIOS call in real mode.
; Drops to 16-bit real mode through code copied to 0x8000 and comes back with paging restored.
RM equ 0x7E00                      ; register block: eax ebx ecx edx esi edi ebp es(16) ds(16)
section .text
global bios_int10
bios_int10:
    pushfd
    cli
    pushad
    cld
    mov esi, rm_blob
    mov edi, 0x8000
    mov ecx, (rm_blob_end - rm_blob + 3) / 4
    rep movsd
    mov esi, [esp + 40]
    mov edi, RM
    mov ecx, 8
    rep movsd
    mov [rm_esp], esp
    sidt [rm_idt]
    sgdt [rm_gdt]
    sgdt [0x7E40]
    mov eax, cr0
    and eax, 0x7FFFFFFF            ; paging off (we run identity mapped)
    mov cr0, eax
    jmp 0x18:0x8000
rm_return:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, [rm_esp]
    mov eax, cr0
    or eax, 0x80000000
    mov cr0, eax
    lidt [rm_idt]
    mov esi, RM
    mov edi, [esp + 40]
    mov ecx, 8
    rep movsd
    popad
    popfd
    ret

section .rodata
rm_blob:                           ; linked anywhere, executed at 0x8000
bits 16
%define AT(l) (0x8000 + (l) - rm_blob)
    mov ax, 0x20
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    lidt [AT(.ivt)]
    mov eax, cr0
    and al, 0xFE
    mov cr0, eax
    jmp 0:AT(.real)
.real:
    xor ax, ax
    mov ds, ax
    mov ss, ax
    mov sp, 0x7C00
    mov eax, [RM]
    mov ebx, [RM + 4]
    mov ecx, [RM + 8]
    mov edx, [RM + 12]
    mov esi, [RM + 16]
    mov edi, [RM + 20]
    mov ebp, [RM + 24]
    mov es, [RM + 28]
    int 0x10
    cli
    mov [cs:RM], eax
    mov [cs:RM + 4], ebx
    mov [cs:RM + 8], ecx
    mov [cs:RM + 12], edx
    mov [cs:RM + 24], ebp
    mov [cs:RM + 28], es
    xor ax, ax
    mov ds, ax
    o32 lgdt [0x7E40]
    mov eax, cr0
    or al, 1
    mov cr0, eax
    jmp dword 0x08:rm_return
.ivt: dw 0x3FF
      dd 0
rm_blob_end:
bits 32

section .bss
rm_esp: resd 1
rm_idt: resb 8
rm_gdt: resb 8
