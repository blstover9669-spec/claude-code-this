#!/bin/sh
# Turn addresses from a FAULT line of the serial log into function names and source lines.
for a in "$@"; do addr2line -f -i -e "$(dirname "$0")/../build/kernel.sym.elf" "0x$a" | paste - - | head -2; done
