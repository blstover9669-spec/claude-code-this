#!/usr/bin/env python3
"""Pack the system image: every file the OSDrive gets on install, each with its SHA-256."""
import hashlib, os, struct, sys, re
build = sys.argv[1]
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
hdr = open(os.path.join(root, "kernel/core/k.h")).read()
version = re.search(r'OS_VERSION\s+"([^"]+)"', hdr)[1]; number = int(re.search(r'OS_BUILD\s+(\d+)', hdr)[1])
files = [("boot/kernel.elf", os.path.join(build, "kernel.elf"))]
if os.path.exists(os.path.join(build, "loader.bin")): files.append(("boot/loader.bin", os.path.join(build, "loader.bin")))
for base in (os.path.join(root, "system"), os.path.join(build, "system")):
    for d, _, fs in sorted(os.walk(base)):
        for f in sorted(fs): p = os.path.join(d, f); files.append(("system/" + os.path.relpath(p, base), p))
ents, blob, off = b"", b"", 64 + 136 * len(files)
for name, path in files:
    data = open(path, "rb").read(); pad = -len(data) % 16
    assert len(name) < 96
    ents += struct.pack("<96sII32s", name.encode(), off, len(data), hashlib.sha256(data).digest()); blob += data + b"\0" * pad; off += len(data) + pad
body = ents + blob
open(os.path.join(build, "system.img"), "wb").write(struct.pack("<8sII16s32s", b"SIMG1", len(files), number, version.encode(), hashlib.sha256(body).digest()) + body)
print("  IMG  system.img %d files, %d KB, version %s build %d" % (len(files), (64 + len(body)) // 1024, version, number))
