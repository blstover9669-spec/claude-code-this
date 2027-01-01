#!/usr/bin/env python3
"""REAL SCRAMBLE's own file, out of the full PC game's data file.

  real_pack.py FULL.pck MAP_PLAIN.scn OUT.pack

Takes what only REAL SCRAMBLE needs (data/real and the pictures made from it)
out of FULL.pck, writes it as a .pck of its own, and squeezes that in pieces
(zstd). MAP_PLAIN.scn: the real map saved without squeezing (it was squeezed in
tiny pieces, which costs 8 MB). The same files always make the same OUT.pack.
quest/scripts/real/real_pack.gd loads it; its numbers are printed here.
Used by tools/real_pack.sh. Needs the Python module zstandard.
"""
import hashlib, struct, sys
from concurrent.futures import ThreadPoolExecutor
import zstandard

PIECE = 16 << 20


def read_pck(path):
    f = open(path, 'rb')
    if f.read(4) != b'GDPC':
        sys.exit('not a .pck: ' + path)
    head = struct.unpack('<4I', f.read(16))
    flags, base = struct.unpack('<IQ', f.read(12))
    f.read(64)
    files = {}
    for _ in range(struct.unpack('<I', f.read(4))[0]):
        name = f.read(struct.unpack('<I', f.read(4))[0]).rstrip(b'\0').decode()
        off, size = struct.unpack('<QQ', f.read(16))
        f.read(16)
        fl, = struct.unpack('<I', f.read(4))
        files[name] = (off + base, size, fl)
    return f, head, files


def main(full, plain, out):
    f, head, files = read_pck(full)
    short = {n.replace('res://', ''): n for n in files}

    def data(n):
        off, size, _ = files[short[n]]
        f.seek(off)
        return f.read(size)

    pick = {n for n in short if n.startswith('data/real/')}
    for n in list(pick):
        if n.endswith('.import'):
            for line in data(n).decode().splitlines():
                if line.startswith('path') and '"res://' in line:
                    pick.add(line.split('"res://')[1].split('"')[0])
    pick = sorted(pick)
    if 'data/real/map2.scn' not in pick:
        sys.exit("the real map isn't in " + full)
    blobs = {n: (open(plain, 'rb').read() if n == 'data/real/map2.scn' else data(n)) for n in pick}
    # the .pck: what's in it, then the files (each starts at a multiple of 32)
    table = b''
    at = 0
    body = []
    for n in pick:
        name = short[n].encode()
        name += b'\0' * (-len(name) % 4)
        b = blobs[n]
        table += struct.pack('<I', len(name)) + name + struct.pack('<QQ', at, len(b)) + hashlib.md5(b).digest() + struct.pack('<I', 0)
        fill = b'\0' * (-len(b) % 32)
        body.append(b + fill)
        at += len(b) + len(fill)
    base = 4 + 16 + 12 + 64 + 4 + len(table)
    gap = -base % 32
    pck = b'GDPC' + struct.pack('<4I', *head) + struct.pack('<IQ', 0, base + gap) + b'\0' * 64 \
        + struct.pack('<I', len(pick)) + table + b'\0' * gap + b''.join(body)
    parts = [pck[i:i + PIECE] for i in range(0, len(pck), PIECE)]
    with ThreadPoolExecutor(4) as ex:
        small = list(ex.map(lambda b: zstandard.ZstdCompressor(level=19).compress(b), parts))
    with open(out, 'wb') as w:
        w.write(b'SSRP' + struct.pack('<I', len(parts)))
        for a, b in zip(parts, small):
            w.write(struct.pack('<II', len(a), len(b)))
        for b in small:
            w.write(b)
    d = open(out, 'rb').read()
    print('%d files' % len(pick))
    print('const SIZE := %d' % len(d))
    print('const SHA := "%s"' % hashlib.sha256(d).hexdigest())
    print('const RAW := %d' % len(pck))


main(*sys.argv[1:4])
