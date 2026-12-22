#!/usr/bin/env python3
"""REAL SCRAMBLE's pictures: how Godot packs each one (for the graphics card,
with smaller copies for far away). Run after Godot has seen new pictures, then
import again: python3 tools/real/import_settings.py quest/data/real/tex"""
import glob
import re
import sys

for f in sorted(glob.glob(sys.argv[1] + "/*.webp.import")):
    n = f.split("/")[-1][:-12]
    s = old = open(f).read()
    if n in ("noise2", "icon"):
        vals = {"compress/mode": "0", "mipmaps/generate": "true", "detect_3d/compress_to": "0"}
    else:
        hq = n.endswith("_n") or n in ("leaves_a", "plants_a", "fur_a", "clouds_a")
        vals = {"compress/mode": "2", "compress/high_quality": "true" if hq else "false", "compress/normal_map": "2",
                "mipmaps/generate": "true", "detect_3d/compress_to": "0", "process/fix_alpha_border": "false", "process/size_limit": "0"}
    for k, v in vals.items():
        s, c = re.subn(r"(?m)^" + re.escape(k) + r"=.*$", k + "=" + v, s)
        if c != 1:
            print("missing", k, f)
    if s != old:
        open(f, "w").write(s)
        print("set", n)
