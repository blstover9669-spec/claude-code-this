#!/usr/bin/env python3
# Makes quest/data/crowd/names.bin: the added bots' name tags, all of them in
# one picture (16 across, 128 x 32 dots each), as "how far from the letter's
# edge" instead of plain letters, so they stay sharp up close.
#   /opt/gus/env/bin/python tools/crowd_names.py [picture.png]
import re, sys, zlib, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'quest')
src = open(os.path.join(root, 'scripts', 'crowd.gd'), encoding='utf-8').read()
names = re.search(r'const NAMES := "([^"]+)"', src).group(1).split()
assert len(names) == len(set(names)) and len(names) >= 200, (len(names), len(set(names)))
names = names[:256]
W, H, COLS, UP, REACH = 128, 32, 16, 4, 5  # REACH: how far the distance goes, in small dots
font = ImageFont.truetype(os.path.join(root, 'data', 'fonts', 'Fredoka.ttf'), 22 * UP)
try:
    font.set_variation_by_axes([600, 100])
except Exception as e:
    print('weight:', e)
out = np.zeros((16 * H, COLS * W), np.uint8)
r = REACH * UP
off = [(dx, dy, (dx * dx + dy * dy) ** 0.5) for dy in range(-r, r + 1) for dx in range(-r, r + 1) if dx * dx + dy * dy <= r * r]
off.sort(key=lambda o: o[2])
for i, name in enumerate(names):
    im = Image.new('L', (W * UP, H * UP), 0)
    ImageDraw.Draw(im).text((W * UP // 2, H * UP // 2), name, fill=255, font=font, anchor='mm')
    m = np.pad(np.array(im) > 127, r)
    assert not m[:, :r + 2 * UP].any() and not m[:, -r - 2 * UP:].any(), name + ' is too long'
    ys = np.arange(H) * UP + UP // 2 + r
    xs = np.arange(W) * UP + UP // 2 + r
    gy, gx = np.meshgrid(ys, xs, indexing='ij')
    inside = m[gy, gx]
    best = np.full(inside.shape, float(r))
    for dx, dy, d in reversed(off):
        best = np.where(m[gy + dy, gx + dx] != inside, d, best)
    sd = np.where(inside, best, -best) / r
    y, x = (i // COLS) * H, (i % COLS) * W
    out[y:y + H, x:x + W] = np.clip((sd * 0.5 + 0.5) * 255.0 + 0.5, 0, 255).astype(np.uint8)
os.makedirs(os.path.join(root, 'data', 'crowd'), exist_ok=True)
raw = zlib.compress(out.tobytes(), 9)
open(os.path.join(root, 'data', 'crowd', 'names.bin'), 'wb').write(raw)
print(len(names), 'names,', len(raw), 'bytes')
if len(sys.argv) > 1:
    Image.fromarray(out).save(sys.argv[1])
