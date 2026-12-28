#!/usr/bin/env python3
"""(P2) Texts in the game's scripts that data/lang/texts.txt has no translation
for (what only developers see stays English: DEV). From the repo root:
    python3 tools/lang/check.py
Some of what it lists isn't shown (names, keys): look, and add what is."""
import glob
import os
import re

import find_texts as F

Q = F.Q
DEV = {"selftest.gd", "dev_menu.gd", "dev_objects.gd", "rolegiver.gd", "rolegiver_flat.gd", "hiddenmenu.gd", "budget.gd", "console.gd", "testing.gd", "mqtt.gd", "netgame.gd", "sfx.gd", "missing_texture.gd", "missing_sound.gd", "monk.gd",
       "monster_look.gd", "death_look.gd", "level.gd", "gift_looks.gd", "og_stand.gd", "name_check.gd", "lang.gd", "online_save.gd", "real_lib.gd", "real_sound.gd", "real_clouds.gd", "real_ropes.gd", "real_fuzz.gd", "real_grass.gd", "real_water.gd", "fuzzmodel.gd"}


def load():
    exact, pats = set(), []
    s = re.sub(r"(?m)^#( .*)?\n", "", open(os.path.join(Q, "data", "lang", "texts.txt"), encoding="utf-8").read())
    for b in re.split(r"\n\s*\n", s):
        q = b.strip("\n").split("\n")
        if len(q) != 4:
            continue
        k = q[0].replace("\\n", "\n")
        if "{" in k:
            pats.append(re.compile("^" + re.escape(k).replace(r"\{n\}", "(.+?)").replace(r"\{t\}", "(.+?)").replace(r"\{d\}", r"([-+]?[0-9][0-9:.,]*)") + "$", re.S))
        else:
            exact.add(k)
    return exact, pats


def covered(s, exact, pats):
    if s in exact or not re.search("[A-Za-z]", s) or any(p.match(s) for p in pats):
        return True
    for sep in ("\n", "  ·  ", " · "):
        if sep in s:
            return all(covered(x, exact, pats) for x in s.split(sep))
    b = s.strip()
    if b != s:
        return covered(b, exact, pats)
    if ": " in s:
        a, c = s.split(": ", 1)
        return a in exact and covered(c, exact, pats)
    return s.rstrip(".") in exact


def main():
    exact, pats = load()
    for f in sorted(glob.glob(os.path.join(Q, "scripts", "*.gd")) + glob.glob(os.path.join(Q, "scripts", "real", "*.gd"))):
        n = os.path.basename(f)
        if n in DEV:
            continue
        src = open(f, encoding="utf-8").read()
        L = src.split("\n")
        out = []
        for l, _, t, b, a in F.strings(src):
            line = L[l - 1]
            if not F.maybe(t, b, a) or "print(" in line or "push_" in line or re.search(r"\bname = $|node_name|\.bus = $|has_feature\($|get_bus_index\($|\.new\(\"|has_node", b):
                continue
            t = t.replace("\\n", "\n").replace('\\"', '"')
            s = re.sub(r"%\.?\d*[df]", "5", re.sub(r"%s", "NAME", t)).replace("%%", "%")
            if not covered(s, exact, pats) and re.search("[a-z]{2} |[A-Z]{3}|[a-z]{3}", s):
                out.append("%d %r" % (l, t[:90]))
        if out:
            print("== %s: %s" % (n, " | ".join(out)))


if __name__ == "__main__":
    main()
