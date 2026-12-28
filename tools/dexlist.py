#!/usr/bin/env python3
"""Minimal DEX reader used by the build and tests: list classes, methods and native functions."""
import struct, sys
class Dex:
    def __init__(s, d):
        s.d = d; h = struct.unpack_from("<20I", d, 32); s.ns, s.os, s.nt, s.ot, s.np, s.op, s.nf, s.of, s.nm, s.om, s.nc, s.oc = h[6:18]
    def u32(s, o): return struct.unpack_from("<I", s.d, o)[0]
    def uleb(s, o):
        r = sh = 0
        while True:
            b = s.d[o]; o += 1; r |= (b & 127) << sh; sh += 7
            if b < 128: return r, o
    def string(s, i): o = s.u32(s.os + 4 * i); _, o = s.uleb(o); e = s.d.index(b"\0", o); return s.d[o:e].decode("utf8", "replace")
    def type(s, i): return s.string(s.u32(s.ot + 4 * i))
    def proto(s, i):
        _, r, p = struct.unpack_from("<III", s.d, s.op + 12 * i); a = ""
        if p: n = s.u32(p); a = "".join(s.type(x) for x in struct.unpack_from("<%dH" % n, s.d, p + 4))
        return "(" + a + ")" + s.type(r)
    def method(s, i): c, p, n = struct.unpack_from("<HHI", s.d, s.om + 8 * i); return s.type(c), s.string(n), s.proto(p)
    def classes(s):
        for i in range(s.nc):
            c, acc, sup, ifs, _, _, data, _ = struct.unpack_from("<8I", s.d, s.oc + 32 * i); ms = []
            if data:
                a, o = s.uleb(data); b, o = s.uleb(o); d, o = s.uleb(o); v, o = s.uleb(o)
                for _ in range(a + b): _, o = s.uleb(o); _, o = s.uleb(o)
                for n in (d, v):
                    m = 0
                    for _ in range(n): x, o = s.uleb(o); m += x; f, o = s.uleb(o); co, o = s.uleb(o); ms.append((m, f, co))
            yield s.type(c), acc, sup, ms
if __name__ == "__main__":
    import collections
    x = Dex(open(sys.argv[1], "rb").read()); by = collections.OrderedDict(); tot = 0
    for c, _, _, ms in x.classes():
        n = [x.method(m)[1:] for m, f, _ in ms if f & 0x100]
        if n: by[c] = n; tot += len(n)
    if len(sys.argv) > 2:
        for c in by:
            if any(p in c for p in sys.argv[2:]): print(c); [print("   ", a, b) for a, b in by[c]]
    else:
        print(x.nc, "classes", x.nm, "methods", tot, "native in", len(by), "classes")
        print(", ".join("%s:%d" % (c[1:-1], len(n)) for c, n in sorted(by.items(), key=lambda t: -len(t[1]))))
