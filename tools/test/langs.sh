#!/bin/bash
# Pictures in the game's languages, next to each other:
#   tools/test/langs.sh OUT.png "ru ja es" VIEW [VIEW[:arg,arg] ...]
# a row for each view, a column for each language (up to 4 at a time)
o=$1; ls_=$2; shift 2; d=$(mktemp -d); t="$(dirname "$0")"; n=0; export RES="${RES:-800x540}"
for v in "$@"; do
  a=(); [ "$v" != "${v%%:*}" ] && IFS=, read -ra a <<< "${v#*:}"
  for l in $ls_; do
    "$t/shot.sh" "${v%%:*}" "$d/$(printf %02d $n)_$l.png" --lang=$l "${a[@]}" > "$d/$n$l.txt" 2>&1 &
    while [ "$(jobs -rp | wc -l)" -ge 4 ]; do wait -n; done
  done; n=$((n+1))
done; wait; grep -h "SCRIPT ERROR" -A2 "$d"/*.txt | sort | uniq -c | head -6
grep -ha "LANG_MISSING" "$d"/*.log | sed 's/.*LANG_MISSING //' | tr '\t' '\n' | sort | uniq -c | sort -rn | cut -c1-140 | head -${MISS:-40}
python3 - "$d" "$o" $ls_ <<'PY'
import sys, glob
from PIL import Image
d, o, ls = sys.argv[1], sys.argv[2], sys.argv[3:]
rows = sorted({f.split('/')[-1][:2] for f in glob.glob(d + '/*.png')})
im = [[Image.open('%s/%s_%s.png' % (d, r, l)).convert('RGB') for l in ls] for r in rows]
w, h = im[0][0].size
s = Image.new('RGB', (w * len(ls), h * len(rows)))
for y, q in enumerate(im):
    for x, p in enumerate(q):
        s.paste(p, (x * w, y * h))
s.save(o)
PY
rm -rf "$d"
