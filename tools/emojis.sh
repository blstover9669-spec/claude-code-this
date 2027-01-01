#!/bin/bash
# The Discord emojis (quest/tools/emoji_scene.gd draws them, in the game itself):
#   tools/emojis.sh /abs/folder
# -> /abs/folder/emojis/NAME.png (128 x 128, see-through; Discord takes the
# file's name as the emoji's name) and /abs/folder/all.png (a sheet to look at)
set -e
out=$1; cd "$(dirname "$0")/.."; PY=${PY:-/opt/gus/env/bin/python}; big=$(mktemp -d); mkdir -p "$out/emojis"
RES=320x180 LIMIT=110 tools/test/shot.sh emojis "$big/shot.png" --frames=7 | grep -a "ERROR" -A2 || true
"$PY" - "$big" "$out" <<'PY'
import os, sys
from PIL import Image
src, out = sys.argv[1:3]
names = ["shroom_happy", "shroom_hi", "shroom_lol", "shroom_love", "shroom_cry", "shroom_it", "shroom_scared", "shroom_cool", "shroom_sus", "shroom_afk", "shroom", "shroom_gg"]
def small(im, n):
    im = im.crop(im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox())
    k = n / max(im.size); w, h = max(1, round(im.width * k)), max(1, round(im.height * k))
    o = Image.new("RGBA", (n, n), (0, 0, 0, 0)); o.paste(im.resize((w, h), Image.LANCZOS), ((n - w) // 2, (n - h) // 2)); return o
big = {n: Image.open(f"{src}/{n}.png").convert("RGBA") for n in names}
sheet = Image.new("RGB", (1200, 900), (49, 51, 56))
for i, n in enumerate(names):
    f = f"{out}/emojis/{n}.png"; small(big[n], 128).save(f, optimize=True)
    im = Image.open(f); assert im.size == (128, 128) and im.mode == "RGBA" and im.getpixel((0, 0))[3] == 0 and os.path.getsize(f) < 256000, n
    e = small(big[n], 264); sheet.paste(e, (18 + 300 * (i % 4), 18 + 300 * (i // 4)), e)
sheet.save(f"{out}/all.png", optimize=True)
print(len(names), "emojis, the biggest file:", max(os.path.getsize(f"{out}/emojis/{n}.png") for n in names) // 1024, "KB")
PY
rm -rf "$big"
