#!/usr/bin/env python3
"""pick.py ALL.jar OUT.jar: the parts of Android 6.0.1's framework that a phone without telephone, NFC, printer or TV needs.
Classes that the kept parts mention are added back, together with their inner classes."""
import struct, sys, zipfile
DROP = '''android/icu/ android/bluetooth/ android/nfc/ android/telecom/ android/renderscript/ android/filterfw/ android/filterpacks/ android/hardware/camera2/ android/hardware/usb/ android/hardware/hdmi/ android/hardware/soundtrigger/ android/hardware/radio/ android/hardware/fingerprint/ android/hardware/location/
android/speech/ android/print/ android/printservice/ android/service/ android/security/ android/ddm/ android/drm/ android/mtp/ android/test/ android/tv/ android/inputmethodservice/ android/media/tv/ android/media/midi/ android/media/browse/ android/media/effect/ android/media/projection/ android/net/wifi/p2p/ android/net/wifi/passpoint/ android/net/nsd/ android/net/dhcp/ android/net/sip/ android/net/rtp/ android/net/ip/ android/app/backup/ android/graphics/pdf/ android/emoji/
com/android/internal/telephony/ com/android/internal/telecom/ com/android/internal/backup/ com/android/internal/net/ com/android/internal/location/ com/android/internal/midi/ com/android/internal/http/ com/android/internal/logging/ com/android/internal/statusbar/ com/android/internal/print/ com/android/internal/hardware/'''.split()
KEEP = ('android/', 'java/', 'javax/', 'libcore/', 'dalvik/', 'org/', 'com/android/internal/', 'sun/', 'com/google/android/collect')
BAD = ('javax/sip/', 'javax/obex/', 'org/apache/http/', 'org/junit', 'java/sql/', 'javax/sql/', 'com/android/internal/os/ZygoteInit')
ROOTS = ('android/app/', 'android/view/', 'android/widget/', 'android/content/', 'android/os/', 'android/text/', 'android/graphics/', 'android/util/', 'android/preference/', 'android/webkit/', 'android/media/', 'android/animation/', 'android/transition/', 'com/android/internal/policy', 'com/android/internal/app', 'com/android/internal/view', 'com/android/internal/widget')
def refs(d):                                                           # class names in a class file's constant pool
    n = struct.unpack_from('>H', d, 8)[0]; o = 10; i = 1; u = {}; c = []
    while i < n:
        t = d[o]
        if t == 1: l = struct.unpack_from('>H', d, o + 1)[0]; u[i] = d[o + 3:o + 3 + l]; o += 3 + l
        elif t in (5, 6): o += 9; i += 1
        elif t in (7, 8, 16, 19, 20):
            if t == 7: c.append(struct.unpack_from('>H', d, o + 1)[0])
            o += 3
        elif t == 15: o += 4
        else: o += 5
        i += 1
    return {(lambda s: s.lstrip('[')[1:].rstrip(';') if s.startswith('[') else s)(u[x].decode()) for x in c}
src = zipfile.ZipFile(sys.argv[1]); every = {n for n in src.namelist() if n.endswith('.class')}
got = {f for f in every if f.startswith(KEEP) and not f.startswith(tuple(DROP)) and not f.startswith(BAD)}; n0 = len(got); extra = {'android/bluetooth/BluetoothAdapter.class'}
for f in sorted(got):
    if f.startswith(ROOTS): extra |= {r + '.class' for r in refs(src.read(f))} & every - got
outer = {f[:-6].split('$')[0] for f in extra}; got |= extra | {f for f in every if f[:-6].split('$')[0] in outer}
out = zipfile.ZipFile(sys.argv[2], 'w', zipfile.ZIP_DEFLATED, compresslevel=1)
for f in sorted(got): out.writestr(f, src.read(f))
out.close(); print(n0, '+', len(got) - n0, 'classes')
