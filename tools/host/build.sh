#!/bin/bash
# build.sh OUT MAIN.c... : compile the APK engine for the host (32-bit)
cd "$(dirname "$0")/../.."; O=$1; shift; T=${HOBJ:-build/host}; mkdir -p $T
F="-m32 -DHOST -msse2 -mfpmath=sse -O1 -g -std=gnu11 -fno-builtin -fno-stack-protector -fno-pie -fno-pic -fno-strict-aliasing -fwrapv -w -D_FORTIFY_SOURCE=0"
SRC="kernel/core/string.c kernel/core/math.c kernel/core/lib.c $(ls kernel/gfx/*.c) kernel/fs/zip.c $(ls kernel/apk/*.c kernel/web/*.c) kernel/ui/icons.c kernel/snd/mixer.c kernel/snd/codec.c kernel/core/clib.c tools/host/host.c third_party/sqlite/sqlite3.c third_party/audio/dr_mp3.c third_party/audio/stb_vorbis.c third_party/quickjs/quickjs.c third_party/quickjs/cutils.c third_party/quickjs/dtoa.c third_party/quickjs/libregexp.c third_party/quickjs/libunicode.c $*"
SQ="$(sed -n '/^EXTRA_sqlite3/,/AUTOVACUUM/p' Makefile | tr -d '\\\\\n' | sed 's/^EXTRA_sqlite3 := //') -Ithird_party/libc"
L=; for f in $SRC; do o=$T/$(echo $f | tr / _).o; L="$L $o"; E=; H="kernel/core/k.h"; CL="-Dclock_gettime=k_clock_gettime -Dgettimeofday=k_gettimeofday -Dabort=k_abort"
    case $f in kernel/apk/*) H="kernel/apk/vm.h kernel/core/k.h kernel/apk/nat.h";; kernel/web/js.c) E=-Ithird_party/libc; H="kernel/web/web.h kernel/web/page.h kernel/web/canvas.h";; kernel/web/*|tools/host/*run.c) H="kernel/web/web.h kernel/web/css.h kernel/web/page.h kernel/web/canvas.h kernel/net/net.h kernel/ui/ui.h kernel/apk/vm.h";; kernel/core/clib.c) E="$CL";; third_party/quickjs/*) E="-O2 -Ithird_party/libc $CL"; H=Makefile;; third_party/sqlite/*) E="$SQ"; H=Makefile;; third_party/audio/*) E="-Ithird_party/libc -DSTB_VORBIS_NO_STDIO -DSTB_VORBIS_NO_PUSHDATA_API"; H=Makefile;; esac
    N=; for h in $f $H; do [ $o -nt $h ] || N=1; done; [ -z "$N" ] || echo "gcc $F $E -c $f -o $o || echo FAILED $f"; done > $T/cmds; xargs -P4 -I{} sh -c "{}" < $T/cmds
gcc -m32 -no-pie -o $O $L -Wl,-z,muldefs -Wl,--unresolved-symbols=ignore-all 2>&1 | grep -v -E 'warning|NOTE' | head
