#!/usr/bin/env python3
"""Rebuild assets/fonts/*.ttf: subset the open-licensed source fonts and convert them to TrueType outlines.
Only needed when changing the character set; the results are committed."""
import sys, os
from fontTools.ttLib import TTFont, newTable
from fontTools.subset import Subsetter, Options
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.ttGlyphPen import TTGlyphPen

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "fonts")
RANGES = [(0x20, 0x7E), (0xA0, 0x17F), (0x192, 0x192), (0x2C6, 0x2DD), (0x384, 0x3CE), (0x400, 0x45F), (0x490, 0x491),
          (0x2010, 0x2026), (0x2030, 0x203A), (0x2044, 0x2044), (0x2070, 0x208E), (0x20A0, 0x20BF), (0x2113, 0x2122), (0x2190, 0x2199), (0x21A9, 0x21AA), (0x21BA, 0x21BB),
          (0x2200, 0x2265), (0x2318, 0x2318), (0x23CE, 0x23CE), (0x2500, 0x257F), (0x2580, 0x25FF), (0x2600, 0x2606), (0x2610, 0x2612), (0x2660, 0x2666), (0x2713, 0x2717), (0x2764, 0x2764), (0xFFFD, 0xFFFD)]
def convert(src, dst, name):
    f = TTFont(src)
    o = Options(); o.layout_features = []; o.hinting = False; o.notdef_outline = True; o.name_IDs = [0, 1, 2, 13, 14]; o.drop_tables += ["GSUB", "GPOS", "GDEF", "DSIG", "STAT", "gasp"]
    s = Subsetter(o); s.populate(unicodes=[c for a, b in RANGES for c in range(a, b + 1)]); s.subset(f)
    if "CFF " in f:
        gs, order, glyphs = f.getGlyphSet(), f.getGlyphOrder(), {}
        for g in order:
            pen = TTGlyphPen(None); gs[g].draw(Cu2QuPen(pen, f["head"].unitsPerEm / 1500, reverse_direction=True)); glyphs[g] = pen.glyph()
        f["loca"] = newTable("loca"); f["glyf"] = t = newTable("glyf"); t.glyphOrder = order; t.glyphs = glyphs
        for g in order: t[g].recalcBounds(t)
        f["hmtx"].metrics = {g: (a, getattr(t[g], "xMin", 0) if t[g].numberOfContours else 0) for g, (a, _) in f["hmtx"].metrics.items()}
        m = f["maxp"]; m.tableVersion = 0x00010000
        for k in "maxZones maxTwilightPoints maxStorage maxFunctionDefs maxInstructionDefs maxStackElements maxSizeOfInstructions maxComponentElements maxPoints maxContours maxCompositePoints maxCompositeContours maxComponentDepth".split(): setattr(m, k, 1)
        del f["CFF "]
        if "VORG" in f: del f["VORG"]
        f["post"].formatType = 3.0; f.sfntVersion = "\0\1\0\0"
    f["post"].formatType = 3.0
    f.save(dst); print(name, os.path.getsize(dst), "bytes,", len(f.getGlyphOrder()), "glyphs")
os.makedirs(OUT, exist_ok=True)
I = "/usr/share/fonts/opentype/inter/"; J = "/usr/share/fonts/truetype/jetbrains-mono/"
convert(I + "Inter-Regular.otf", OUT + "/ui-regular.ttf", "ui-regular")
convert(I + "Inter-SemiBold.otf", OUT + "/ui-bold.ttf", "ui-bold")
convert(J + "JetBrainsMono-Regular.ttf", OUT + "/mono.ttf", "mono")
