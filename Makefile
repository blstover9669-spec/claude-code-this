# SansasOS build. `make` produces dist/SansasOS.iso; `make run` starts it in QEMU.
CC      := gcc
B       := build
ISO     := dist/SansasOS.iso
CFLAGS  := -m32 -march=pentium4 -msse2 -mfpmath=sse -mno-sse3 -O2 -g -std=gnu11 -ffreestanding -fno-builtin-printf \
           -fno-stack-protector -fno-pic -fno-pie -fno-strict-aliasing -fno-asynchronous-unwind-tables -fwrapv \
           -ffunction-sections -fdata-sections -Wall -Wextra -Wno-unused-parameter -Wno-missing-field-initializers \
           -Werror=incompatible-pointer-types -Werror=int-conversion -Werror=implicit-function-declaration -Werror=stringop-overflow -Wno-misleading-indentation -Wno-sign-compare -Wno-unused-function -nostdlib
SRC     := $(sort $(wildcard kernel/*/*.c))
TP      := $(sort $(wildcard third_party/bearssl/src/*.c third_party/bearssl/src/*/*.c)) third_party/sqlite/sqlite3.c third_party/audio/dr_mp3.c third_party/audio/stb_vorbis.c $(sort $(wildcard third_party/brotli/*.c third_party/webp/src/*/*.c)) \
           $(addprefix third_party/quickjs/,quickjs.c cutils.c dtoa.c libregexp.c libunicode.c)
EXTRA_tls := -Ithird_party/libc -Ithird_party/bearssl/inc
ASM     := $(wildcard kernel/*/*.asm)
OBJ     := $(SRC:%.c=$B/%.o) $(TP:%.c=$B/%.o) $(ASM:%.asm=$B/%.asm.o)
EXTRA_sqlite3 := -DSQLITE_OS_OTHER=1 -DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_TEMP_STORE=3 -DSQLITE_DEFAULT_MEMSTATUS=0 \
           -DSQLITE_ENABLE_FTS3 -DSQLITE_ENABLE_FTS3_BACKWARDS -DSQLITE_ENABLE_FTS4 -DSQLITE_OMIT_DEPRECATED -DSQLITE_DISABLE_INTRINSIC -DSQLITE_DEFAULT_AUTOVACUUM=1
EXTRA_stb_vorbis := -DSTB_VORBIS_NO_STDIO -DSTB_VORBIS_NO_PUSHDATA_API
EXTRA_js := -Ithird_party/libc
EXTRA_webfont := -Ithird_party/libc -Ithird_party/brotli
EXTRA_unbr := $(EXTRA_webfont)
EXTRA_webp := -Ithird_party/libc
EXTRA_interp := -Wno-override-init -fno-gcse
LIBGCC  := $(shell $(CC) -m32 -print-libgcc-file-name)

all: $(ISO)

$B/%.o: %.c
	@mkdir -p $(@D)
	@echo "  CC   $<"
	@$(CC) $(CFLAGS) $(EXTRA_$(notdir $*)) -MMD -MP -c $< -o $@
$B/third_party/%.o: third_party/%.c
	@mkdir -p $(@D)
	@$(CC) $(CFLAGS) -w -Ithird_party/libc -Ithird_party/brotli -Ithird_party/webp -Ithird_party/bearssl/inc -Ithird_party/bearssl/src -DBR_USE_URANDOM=0 -DBR_USE_UNIX_TIME=0 -DBR_RDRAND=0 $(EXTRA_$(notdir $*)) -c $< -o $@
$B/%.asm.o: %.asm
	@mkdir -p $(@D)
	@echo "  ASM  $<"
	@nasm -f elf32 $< -o $@

$B/kernel.sym.elf: $(OBJ) $(LIBS) boot/kernel.ld
	@echo "  LD   $@"
	@ld -m elf_i386 -T boot/kernel.ld --gc-sections -z noexecstack --no-warn-rwx-segments -o $@ $(OBJ) $(LIBS) $(LIBGCC)
$B/kernel.elf: $B/kernel.sym.elf
	@objcopy --strip-all $< $@
	@grub-file --is-x86-multiboot $@

FW := $B/system/framework/core.dex
$(FW): $(shell find framework -type f)
	@framework/make.sh $(@D) && touch $@
$B/system.img: tools/mksys.py $B/kernel.elf $(FW) $(shell find system -type f)
	@python3 tools/mksys.py $B

$(ISO): $B/kernel.elf $B/system.img boot/grub.cfg $(wildcard apps/sapp/*.sapp apps/apk/*.apk)
	@mkdir -p $B/iso/boot/grub $B/iso/apps dist
	@rm -f $B/iso/apps/* && cp $(wildcard apps/sapp/*.sapp apps/apk/*.apk) $B/iso/apps/
	@cp $B/kernel.elf $B/system.img $B/iso/boot/ && cp boot/grub.cfg $B/iso/boot/grub/
	@grub-mkrescue -o $@ $B/iso -volid SANSASOS --fonts="" --locales="" --themes="" >/dev/null 2>$B/grub.log || (cat $B/grub.log; false)
	@ls -la $@ | awk '{print "  ISO  " $$NF " " $$5 " bytes"}'

run: $(ISO)
	qemu-system-i386 -m 512 -cdrom $(ISO) -boot d -hda $B/disk.img -serial stdio
clean:
	rm -rf $B
.PHONY: all run clean
-include $(OBJ:.o=.d)
