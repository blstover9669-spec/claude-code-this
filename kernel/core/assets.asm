; Files compiled into the kernel so recovery screens work with no drive at all.
section .rodata
%macro BLOB 2
global %1
global %1_end
align 16
%1: incbin %2
%1_end:
%endmacro
BLOB font_regular, "assets/fonts/ui-regular.ttf"
BLOB font_bold,    "assets/fonts/ui-bold.ttf"
BLOB font_mono,    "assets/fonts/mono.ttf"
