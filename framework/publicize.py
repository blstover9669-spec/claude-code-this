#!/usr/bin/env python3
"""publicize.py IN.jar OUT.jar: copies Android's class files with every member made public, so that
SansasOS's own system services can be compiled against framework internals."""
import struct, sys, zipfile
def pub(d):
    d = bytearray(d); n = struct.unpack_from(">H", d, 8)[0]; o = 10; i = 1; utf = {}
    while i < n:
        t = d[o]
        if t == 1: l = struct.unpack_from(">H", d, o + 1)[0]; utf[i] = bytes(d[o + 3:o + 3 + l]); o += 3 + l
        elif t in (5, 6): o += 9; i += 1
        elif t in (7, 8, 16, 19, 20): o += 3
        elif t == 15: o += 4
        else: o += 5
        i += 1
    def fix(p, cls=False):
        a = struct.unpack_from(">H", d, p)[0]; struct.pack_into(">H", d, p, (a & ~(6 if not cls else 0x16)) | 1)
    fix(o, True); o += 6; k = struct.unpack_from(">H", d, o)[0]; o += 2 + 2 * k
    def attrs(o):
        c = struct.unpack_from(">H", d, o)[0]; o += 2
        for _ in range(c):
            nm, l = struct.unpack_from(">HI", d, o)
            if utf.get(nm) == b"InnerClasses":
                q = o + 8
                for _ in range(struct.unpack_from(">H", d, o + 6)[0]):
                    a = struct.unpack_from(">H", d, q + 6)[0]; struct.pack_into(">H", d, q + 6, (a & ~6) | 1); q += 8
            o += 6 + l
        return o
    for _ in range(2):
        c = struct.unpack_from(">H", d, o)[0]; o += 2
        for _ in range(c): fix(o); o = attrs(o + 6)
    attrs(o); return bytes(d)
z = zipfile.ZipFile(sys.argv[1]); w = zipfile.ZipFile(sys.argv[2], "w", zipfile.ZIP_STORED)
for i in z.infolist():
    b = z.read(i); w.writestr(i.filename, pub(b) if i.filename.endswith(".class") and i.filename.startswith(("android/", "com/android/")) else b)
w.close()
