#!/usr/bin/env python3
"""Turns NotoColorEmoji.ttf into system/fonts/emoji.bin: small pictures, found by character.
mkemoji.py NotoColorEmoji.ttf emoji.bin   (needs fonttools and Pillow; the result is in the repository, so a normal build does not run this)
File: "EMO1", count, then count entries sorted by code (u32 code, u32 offset, u32 length), then PNG files of 64 x 60 pixels.
Flags are pairs of letters: code 0xF1000000 + first * 26 + second. Bit 31 marks characters that are emoji even without U+FE0F."""
import io, struct, sys
from fontTools.ttLib import TTFont
from PIL import Image
f = TTFont(sys.argv[1]); cmap = f.getBestCmap(); order = {n: i for i, n in enumerate(f.getGlyphOrder())}
strike = f["CBDT"].strikeData[0]; want = {}
for cp, name in cmap.items():
    if name in strike and cp > 0xFF: want[cp] = name
liga = f["GSUB"].table.LookupList.Lookup
for lk in liga:
    for st in lk.SubTable:
        st = getattr(st, "ExtSubTable", st)
        if not hasattr(st, "ligatures"): continue
        for first, ls in st.ligatures.items():
            for l in ls:
                seq = [first] + l.Component; cps = [next((c for c, n in cmap.items() if n == g), 0) for g in seq] if len(seq) == 2 else []
                if len(cps) == 2 and all(0x1F1E6 <= c <= 0x1F1FF for c in cps) and l.LigGlyph in strike: want[0xF1000000 + (cps[0] - 0x1F1E6) * 26 + cps[1] - 0x1F1E6] = l.LigGlyph
# shown as text unless U+FE0F follows
TEXT = set([0x203C, 0x2049, 0x2122, 0x2139, 0x3030, 0x303D, 0x3297, 0x3299]) | set(range(0x2190, 0x21FF)) | {0x2328, 0x23CF, 0x23ED, 0x23EE, 0x23EF, 0x23F1, 0x23F2, 0x23F8, 0x23F9, 0x23FA, 0x24C2, 0x25AA, 0x25AB, 0x25B6, 0x25C0, 0x25FB, 0x25FC} | {c for c in range(0x2600, 0x27C0) if c not in (0x2614, 0x2615, *range(0x2648, 0x2654), 0x267F, 0x2693, 0x26A1, 0x26AA, 0x26AB, 0x26BD, 0x26BE, 0x26C4, 0x26C5, 0x26CE, 0x26D4, 0x26EA, 0x26F2, 0x26F3, 0x26F5, 0x26FA, 0x26FD, 0x2705, 0x270A, 0x270B, 0x2728, 0x274C, 0x274E, 0x2753, 0x2754, 0x2755, 0x2757, 0x2795, 0x2796, 0x2797, 0x27B0, 0x27BF)} | {0x2934, 0x2935, 0x2B05, 0x2B06, 0x2B07}
out = []
for cp, name in sorted(want.items()):
    im = Image.open(io.BytesIO(strike[name].imageData)).convert("RGBA").resize((64, 60), Image.LANCZOS); q = im.quantize(96, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE); b = io.BytesIO(); q.save(b, "PNG", optimize=True)
    out.append((cp, cp not in TEXT, b.getvalue()))
head, blob, base = b"", b"", 8 + 12 * len(out)
for cp, emo, d in out: head += struct.pack("<III", cp, base + len(blob), len(d) | (0x80000000 if emo else 0)); blob += d
open(sys.argv[2], "wb").write(b"EMO1" + struct.pack("<I", len(out)) + head + blob); print(len(out), "emoji,", (base + len(blob)) // 1024, "KB")
