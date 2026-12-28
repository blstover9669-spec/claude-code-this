#!/usr/bin/env python3
"""(P2) Every string in the game's scripts that could be a text players see.
    python3 tools/lang/find_texts.py [file ...]      file:line  "text"
"""
import glob
import os
import re
import sys

Q = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "quest")
SKIP = {"selftest.gd"}


def strings(src):
    """(line, column, text, what's before it) of every string literal, comments left out"""
    i, n, line, start = 0, len(src), 1, 0
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1
            start = i + 1
            i += 1
        elif c == "#":
            while i < n and src[i] != "\n":
                i += 1
        elif c in "\"'":
            q = src[i:i + 3] if src[i:i + 3] in ('"""', "'''") else c
            j = i + len(q)
            l0 = line
            while src[j:j + len(q)] != q:
                if src[j] == "\\":
                    j += 1
                if src[j] == "\n":
                    line += 1
                j += 1
            yield l0, i - start, src[i + len(q):j], src[max(start, i - 60):i], src[j + len(q):j + len(q) + 12]
            i = j + len(q)
        else:
            i += 1


def maybe(t, before, after):
    if not re.search("[A-Za-z]", t) or len(t) < 2:
        return False
    if re.search(r"(print|printerr|push_warning|push_error|preload|load|get_node|has_section_key|set_shader_parameter|get_shader_parameter|has_method|emit_signal|name_to_tag|get_environment|has_environment|get_value|set_value|begins_with|ends_with)\($", before.rstrip()) or re.search(r"[&^$]$", before):
        return False
    if re.match(r"^(res|user|https?|wss?)://", t) or re.match(r"^#?[0-9a-fA-F]{6,8}$", t) or t.startswith("--") or t.startswith("/"):
        return False
    if re.fullmatch(r"[a-z0-9_./:%\-]+", t): # an id, a path
        return False
    if "shader_type" in t or "uniform " in t or "vec3" in t or "varying " in t:
        return False
    return True


def main():
    files = sys.argv[1:] or sorted(glob.glob(os.path.join(Q, "scripts", "*.gd")) + glob.glob(os.path.join(Q, "scripts", "real", "*.gd")))
    for f in files:
        if os.path.basename(f) in SKIP:
            continue
        out = [(l, t) for l, _, t, b, a in strings(open(f, encoding="utf-8").read()) if maybe(t, b, a)]
        if out:
            print("== " + os.path.basename(f))
            for l, t in out:
                print("%d\t%s" % (l, t.replace("\n", "\\n")[:260]))


if __name__ == "__main__":
    main()
