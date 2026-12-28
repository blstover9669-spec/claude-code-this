#!/usr/bin/env python3
"""mkres.py ALL.jar OUT.apk: Android's own resources, cut down to English, phone layouts and this screen's density."""
import struct, sys, zipfile
src = zipfile.ZipFile(sys.argv[1]); d = src.read("resources.arsc"); U16 = lambda o: struct.unpack_from("<H", d, o)[0]; U32 = lambda o: struct.unpack_from("<I", d, o)[0]
class Pool:
    def __init__(s, o):
        s.n, s.ns, s.flags, ss, st = struct.unpack_from("<5I", d, o + 8); s.utf8 = bool(s.flags & 256); h = U16(o + 2); s.off = struct.unpack_from("<%dI" % s.n, d, o + h); s.soff = struct.unpack_from("<%dI" % s.ns, d, o + h + 4 * s.n); s.s = o + ss; s.t = o + st
    def raw(s, i):                                                     # bytes of one entry including lengths and terminator
        o = b = s.s + s.off[i]
        if s.utf8:
            o += 2 if d[o] & 128 else 1; n = d[o]; o += 1
            if n & 128: n = (n & 127) << 8 | d[o]; o += 1
            return d[b:o + n + 1], d[o:o + n].decode("utf8", "replace")
        n = U16(o); o += 2
        if n & 0x8000: n = (n & 0x7FFF) << 16 | U16(o); o += 2
        return d[b:o + 2 * n + 2], d[o:o + 2 * n].decode("utf-16le", "replace")
    def spans(s, i):
        o = s.t + s.soff[i]; r = []
        while U32(o) != 0xFFFFFFFF: r.append(struct.unpack_from("<3I", d, o)); o += 12
        return r
def keep(c):                                                           # ResTable_config at offset c
    sz = U32(c); lang = d[c + 8:c + 10]; reg = d[c + 10:c + 12]
    if U32(c + 4): return False
    if lang.strip(b"\0") and not (lang == b"en" and reg in (b"\0\0", b"US")): return False
    if sz >= 32:
        lay, ui, sw = d[c + 28], d[c + 29], U16(c + 30)
        if (ui & 15) not in (0, 1) or sw >= 480 or (lay & 15) > 2 or (lay & 0xC0) == 0x80: return False
    if sz >= 36 and (U16(c + 32) >= 600 or U16(c + 34) >= 700): return False
    if sz >= 53 and d[c + 52] & 3 == 2: return False
    return U16(c + 24) <= 23
def entries(t):                                                       # {index: (offset, size)} of a type chunk
    n, es = U32(t + 12), U32(t + 16); h = U16(t + 2); r = {}
    for i in range(n):
        o = U32(t + h + 4 * i)
        if o == 0xFFFFFFFF: continue
        e = t + es + o; r[i] = (e, U16(e) + (12 * U32(e + 12) if U16(e + 2) & 1 else 8))
    return r
o = U16(2); pool = None; pkg = None
while o < len(d):
    if U16(o) == 1: pool = Pool(o)
    elif U16(o) == 0x200: pkg = o
    o += U32(o + 4)
specs = []; types = {}; q = pkg + U16(pkg + 2); end = pkg + U32(pkg + 4); order = []
while q < end:
    k = U16(q)
    if k == 0x202: order.append(("s", q))
    elif k == 0x201: order.append(("t", q)); types.setdefault(d[q + 8], []).append(q)
    q += U32(q + 4)
RANK = {0: 0, 240: 0, 0xFFFE: 0, 0xFFFF: 0, 320: 1, 480: 2, 160: 3, 640: 4, 213: 5, 120: 6}
chosen = {}                                                             # type chunk -> entries kept
for tid, ch in types.items():
    have = {}; ok = [t for t in ch if keep(t + 20)]
    for t in sorted(ok, key=lambda t: RANK.get(U16(t + 20 + 14), 9)):
        r = RANK.get(U16(t + 20 + 14), 9); base = d[t + 20:t + 34] + d[t + 36:t + 20 + U32(t + 20)]; es = entries(t); use = {}
        for i, e in es.items():
            if r and (i, base) in have: continue                       # a better density of the same picture exists
            use[i] = e
            if U16(t + 20 + 14) not in (0,): have[(i, base)] = 1
        if use: chosen[t] = use
used = set()
def vals(e):
    if U16(e + 2) & 1: return [e + 16 + 12 * i + 4 for i in range(U32(e + 12))]
    return [e + 8]
for t, use in chosen.items():
    for e, _ in use.values():
        for v in vals(e):
            if d[v + 3] == 3: used.add(U32(v + 4))
extra = set()
for i in used:
    if i < pool.ns:
        for a, _, _ in pool.spans(i): extra.add(a)
used |= extra; lst = sorted(i for i in used if i < pool.ns) + sorted(i for i in used if i >= pool.ns); remap = {x: i for i, x in enumerate(lst)}; ns = sum(1 for i in lst if i < pool.ns)
def align(b, n=4): return b + b"\0" * (-len(b) % n)
sd = b""; so = []; parts = []; pos = 0
for i in lst: r = pool.raw(i)[0]; so.append(pos); parts.append(r); pos += len(r)
sd = align(b"".join(parts)); td = b""; to = []
for i in lst[:ns]: to.append(len(td)); td += b"".join(struct.pack("<3I", remap[a], b, c) for a, b, c in pool.spans(i)) + b"\xff" * 4
if ns: td += b"\xff" * 8
hd = 28 + 4 * len(lst) + 4 * ns; pc = struct.pack("<HHIIIIII", 1, 28, hd + len(sd) + len(td), len(lst), ns, pool.flags & ~1, hd, hd + len(sd) if ns else 0) + struct.pack("<%dI" % len(so), *so) + struct.pack("<%dI" % ns, *to) + sd + td
body = b""; h = U16(pkg + 2); ts, ks = U32(pkg + 268), U32(pkg + 276); tp = d[pkg + ts:pkg + ts + U32(pkg + ts + 4)]; kp = d[pkg + ks:pkg + ks + U32(pkg + ks + 4)]
for kind, q in order:
    if kind == "s": body += d[q:q + U32(q + 4)]; continue
    if q not in chosen: continue
    use = chosen[q]; n = U32(q + 12); hs = U16(q + 2); off = [0xFFFFFFFF] * n; data = bytearray()
    for i in sorted(use):
        e, sz = use[i]; off[i] = len(data); b = bytearray(d[e:e + sz])
        for v in vals(e):
            if d[v + 3] == 3: struct.pack_into("<I", b, v - e + 4, remap[U32(v + 4)])
        data += b
    head = bytearray(d[q:q + hs]); es = hs + 4 * n; struct.pack_into("<I", head, 4, es + len(data)); struct.pack_into("<I", head, 16, es); body += bytes(head) + struct.pack("<%dI" % n, *off) + bytes(data)
ph = bytearray(d[pkg:pkg + h]); struct.pack_into("<I", ph, 268, h); struct.pack_into("<I", ph, 276, h + len(tp)); struct.pack_into("<I", ph, 4, h + len(tp) + len(kp) + len(body))
out = pc + bytes(ph) + tp + kp + body; arsc = struct.pack("<HHII", 2, 12, 12 + len(out), 1) + out
names = {pool.raw(i)[1] for i in lst}; w = zipfile.ZipFile(sys.argv[2], "w"); info = zipfile.ZipInfo("resources.arsc", (2026, 1, 1, 0, 0, 0)); info.compress_type = zipfile.ZIP_STORED; w.writestr(info, arsc); n = 0; tot = 0
all_ = set(src.namelist())
for f in sorted(x for x in names if x.startswith("res/") and x in all_):
    b = src.read(f); n += 1; tot += len(b)
    if f.endswith((".ogg", ".mp3")): continue
    i = zipfile.ZipInfo(f, (2026, 1, 1, 0, 0, 0)); i.compress_type = zipfile.ZIP_STORED if f.endswith(".png") else zipfile.ZIP_DEFLATED; w.writestr(i, b)
w.close(); print("resources.arsc %d -> %d, %d files, %d bytes" % (len(d), len(arsc), n, tot))
