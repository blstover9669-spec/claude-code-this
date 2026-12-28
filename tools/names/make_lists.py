#!/usr/bin/env python3
"""(P2) The gibberish detector's lists: one .txt for each language the game
speaks (quest/data/names/names_en.txt, names_es.txt, names_ru.txt,
names_ja.txt), up to 150,000 names and words each, and how the letters of that
language go together (sounds.json). Russian and Japanese are written in A to Z.
Swear words are left out. NameCheck (quest/scripts/name_check.gd) uses them.

Every .txt: COMMON and how many, those (common words: one of them anywhere in a
name makes it fine), then ALL and how many, those (everything), both A to Z.

Needs numpy, and the sources in one folder (see SOURCES below):
    python3 tools/names/make_lists.py FOLDER          makes the files
    python3 tools/names/make_lists.py FOLDER --try    ...and tries them out
    python3 tools/names/make_lists.py FOLDER --lists  only the .txt files
"""
import collections
import csv
import functools
import hashlib
import io
import json
import math
import os
import random
import re
import sys
import zipfile

import numpy as np

SOURCES = """What the names and words in here come from

English   surnames: US Census Bureau, 2010 (public domain); first names: US
          Census Bureau, 1990 (public domain); words: dwyl/english-words (The
          Unlicense); how common words are: hermitdave/FrequencyWords, from
          OpenSubtitles (CC BY-SA 4.0)
Spanish   names and surnames: INE, Instituto Nacional de Estadistica (Spain),
          through marcboquet/spanish-names; words: an-array-of-spanish-words
          (MIT, Zeke Sikelianos); FrequencyWords (CC BY-SA 4.0)
Russian   surnames and words: danakt/russian-words (MIT); FrequencyWords (CC
          BY-SA 4.0); written in A to Z by us
Japanese  names and words: Mozc's open dictionary (BSD-3-Clause, Google; made
          from IPAdic, NAIST, and others: see Mozc's README); written in A to
          Z by us

These lists were cut down, sorted and written in A to Z. The files names_*.txt
may be used under CC BY-SA 4.0 too.
"""
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "quest", "data", "names")
MOST = 150000
COMMON = 12000
LONGEST = 12

CYR = dict(zip("абвгдезийклмнопрстуфыэ", "a b v g d e z i y k l m n o p r s t u f y e".split()))
CYR.update({"ё": "yo", "ж": "zh", "х": "h", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "sch", "ъ": "", "ь": "", "ю": "yu", "я": "ya"})
KANA = {}
for row in ("a i u e o|あいうえお", "ka ki ku ke ko|かきくけこ", "sa shi su se so|さしすせそ", "ta chi tsu te to|たちつてと", "na ni nu ne no|なにぬねの", "ha hi fu he ho|はひふへほ", "ma mi mu me mo|まみむめも", "ya yu yo|やゆよ",
            "ra ri ru re ro|らりるれろ", "wa o n vu|わをんゔ", "ga gi gu ge go|がぎぐげご", "za ji zu ze zo|ざじずぜぞ", "da ji zu de do|だぢづでど", "ba bi bu be bo|ばびぶべぼ", "pa pi pu pe po|ぱぴぷぺぽ"):
    a, b = row.split("|")
    KANA.update(dict(zip(b, a.split())))


def latin(s):
    s = s.lower()
    for a, b in zip("áéíóúüñàèìòùâêîôûäëïöçã", "aeiouunaeiouaeiouaeioca"):
        s = s.replace(a, b)
    return s


def cyr(s):
    return "".join(CYR.get(c, c) for c in s.lower())


def kana(s):
    s = "".join(chr(ord(c) - 0x60) if "ァ" <= c <= "ヶ" else c for c in s)
    out = ""
    twice = False
    for i, c in enumerate(s):
        if c == "っ":
            twice = True
            continue
        if c == "ー":
            continue
        if c in "ゃゅょ" and out.endswith("i"):
            y = {"ゃ": "a", "ゅ": "u", "ょ": "o"}[c]
            out = out[:-1] + ("" if re.search("(sh|ch|j)i$", out) else "y") + y
            continue
        if c in "ぁぃぅぇぉ":
            v = {"ぁ": "a", "ぃ": "i", "ぅ": "u", "ぇ": "e", "ぉ": "o"}[c]
            out = (out[:-1] if out else "") + v
            continue
        r = KANA.get(c)
        if r is None:
            return ""
        if twice:
            r = r[0] + r
            twice = False
        out += r
    return out


def load(src):
    p = lambda f: os.path.join(src, f)
    text = lambda f, enc="utf-8": open(p(f), encoding=enc, errors="replace").read().split("\n")
    freq = lambda l, f: [(f(x.split(" ")[0])) for x in text("fq_%s.txt" % l) if x]
    z = zipfile.ZipFile(p("en_sur.zip"))
    sur = [r[0] for r in csv.reader(io.TextIOWrapper(z.open([x for x in z.namelist() if x.endswith(".csv")][0]))) if r][1:]
    first = [x.split()[0] for f in ("en_f.txt", "en_m.txt") for x in text(f) if x.strip()]
    en = [latin(x) for x in first] + [latin(x) for x in sur[:62000]], [x.strip() for x in text("en_words.txt")]
    es_n = [latin(q) for f in ("es_m.csv", "es_f.csv", "es_sur.csv") for x in text(f)[1:] if x for q in x.split(",")[0].split()]
    es = es_n, [latin(x) for x in json.load(open(p("es_words.json"), encoding="utf-8"))]
    ru = [cyr(x.strip()) for x in text("ru_sur.txt", "cp1251")], [cyr(x.strip()) for x in text("ru_words.txt", "cp1251")]
    # (Mozc: reading, two word kinds, how rare, how it's written; 1920 to 1926 are names)
    jn, jw = [], []
    for f in sorted(x for x in os.listdir(src) if re.fullmatch(r"ja_\d\.txt", x)):
        for x in text(f):
            q = x.split("\t")
            if len(q) > 4:
                (jn if 1917 <= int(q[1]) <= 1927 else jw).append((int(q[3]), kana(q[0])))
    ja = [x for _, x in sorted(jn)], [x for _, x in sorted(jw)]
    fr = {"en": freq("en", latin), "es": freq("es", latin), "ru": freq("ru", cyr), "ja": [x for _, x in sorted(jn + jw)]}
    bad = set()
    for l, f in (("en", latin), ("es", latin), ("ru", cyr), ("ja", kana)):
        bad |= {re.sub("[^a-z]", "", f(x.strip())) for x in text("bad_%s.txt" % l)}
    bad = {x for x in bad if len(x) >= 3}
    return {"en": en, "es": es, "ru": ru, "ja": ja}, fr, bad


# bad words with an ending, that the lists of bad words don't have (only their
# marks: they aren't written down here), and one no word may have in it
RUDE = set((
    "093b7636b2 098212b98c 0d73e6b338 158869a973 17bde8b406 1db64d8c4b 1e3466f696 2189c0ed71 235e285376 295a73716a 39c57d07ad 3bebd22d8c "
    "3dc769bb32 3e8716c272 3f8c49ce28 4256ab1c1e 44cc5f9768 45cd3e1bb4 460325ce64 480d2a51ce 4d99251b72 4e96473a56 5178358a5a 528d1fade6 "
    "58165508c6 614e50a481 63bd9333b1 652ba5ce3d 693ee9961b 6ada028b2d 717164af49 7602c1a4a3 7bc671151c 86119140b8 886d51e97a 8a16194900 "
    "92a9bf818e 972068c983 9e7e1870c4 9ff6fa40d0 a24ae3f2c6 a7a66ecc0c acefec684e affc875700 b0a73c9b5f b274470eec b3b8fad56f b81d6dc258 "
    "bb3631d23e bd331fb1d2 bfde3a00be c1cabb6f6e c9a9203acd ca05283dee ca7fd2b4cc d681245014 dc2abe4ed2 e1bdc97638 e206090691 e5ba114641 "
    "e9143a2903 f8533fd778 f8a40ad89e f9d0d9b18a fd70ad909b "
).split())
RUDE_PART = "038c9ccdd2"


@functools.lru_cache(None)
def mark(x):
    return hashlib.sha256(x.encode()).hexdigest()[:10]


def rude(w):
    return mark(w) in RUDE or any(mark(w[i:i + 4]) == RUDE_PART for i in range(len(w) - 3))


def clean(words, bad):
    long_bad = re.compile("|".join(sorted(b for b in bad if len(b) >= 4)))
    vowel = re.compile("[aeiouy]")
    out = {}
    for w in words:
        if 3 <= len(w) <= LONGEST and w.isascii() and w.isalpha() and w not in out and w not in bad and vowel.search(w) and not long_bad.search(w):
            out[w] = True
    return list(out)


# ------------------------------------------------------------- how it sounds
AZ = "abcdefghijklmnopqrstuvwxyz"
IX = {c: i + 1 for i, c in enumerate(AZ)}
IX["^"] = 0
IX["$"] = 27


def pair_table(words):
    n = np.zeros((28, 28))
    for w in words:
        q = [0] + [IX[c] for c in w] + [27]
        for a, b in zip(q, q[1:]):
            n[a, b] += 1
    return np.log((n + 2) / (n.sum(1, keepdims=True) + 2 * 28))


def feats(s, T):
    q = [0] + [IX[c] for c in s] + [27]
    p = sorted(T[a, b] for a, b in zip(q, q[1:]))
    run = max(len(r) for r in re.split("[aeiouy]+", s))
    vrun = max(len(r) for r in re.split("[^aeiouy]+", s))
    v = sum(c in "aeiouy" for c in s) / len(s)
    return [sum(p) / len(p), sum(p[:3]) / len(p[:3]), min(run, 6), min(vrun, 5), v, abs(v - 0.4)]


ROWS = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]


def mash(n, rnd):
    out = ""
    r = rnd.choice(ROWS)
    i = rnd.randrange(len(r))
    for _ in range(n):
        if rnd.random() < 0.25:
            r = rnd.choice(ROWS)
        i = max(0, min(len(r) - 1, i + rnd.choice([-3, -2, -1, 1, 2, 3])))
        out += r[i]
    return out


def random_ones(k, rnd):
    return ["".join(rnd.choice(AZ) for _ in range(rnd.randint(6, 12))) for _ in range(k)], [mash(rnd.randint(6, 12), rnd) for _ in range(k)]


def train(words, T, extra, rnd):
    good = [w for w in rnd.sample(words, min(len(words), 30000)) if len(w) >= 6] + extra
    r, m = random_ones(9000, rnd)
    bad = r + m
    X = np.array([feats(x, T) for x in good + bad])
    y = np.array([0.0] * len(good) + [1.0] * len(bad))
    k = np.where(y == 1, len(good) / len(bad), 1.0)
    m, s = X.mean(0), X.std(0)
    Z = np.c_[(X - m) / s, np.ones(len(X))]
    w = np.zeros(Z.shape[1])
    for _ in range(500):
        p = 1 / (1 + np.exp(-Z @ w))
        w -= 1.0 * (Z.T @ ((p - y) * k)) / k.sum()
    return m, s, w


# --------------------------------------------------------------- the rule
LEET = str.maketrans("4310578", "aeiostb")
LIMIT = {"en": 0.9, "es": 0.0, "ru": -0.6, "ja": -0.8}


class Checker:
    def __init__(self, lists, common, sounds):
        self.S = {l: set(v) for l, v in lists.items()}
        self.C = {l: set(v) for l, v in common.items()}
        self.sounds = sounds

    def pieces(self, s, S):
        ok = [True] + [False] * len(s)
        for j in range(3, len(s) + 1):
            ok[j] = any(ok[i] and s[i:j] in S for i in range(0, j - 2))
        return ok[-1]

    def fine_in(self, s, l):
        n = len(s)
        S, C = self.S[l], self.C[l]
        if self.pieces(s, S):
            return True
        for i in range(n):
            for j in range(i + 4, n + 1):
                p = s[i:j]
                if p in C and (j - i >= 5 or (j - i) * 2 >= n):
                    return True
                if j - i >= 5 and (j - i) * 2 >= n and p in S:
                    return True
        T, m, sd, w = self.sounds[l]
        return float(np.r_[(np.array(feats(s, T)) - m) / sd, 1] @ w) <= LIMIT[l]

    def gibberish(self, name):
        n = name.lower()
        forms = {re.sub("[^a-z]", "", n), re.sub("[^a-z]", "", n.translate(LEET))}
        if max(len(x) for x in forms) <= 5:
            return False
        for s in forms:
            if len(s) <= 5:
                continue
            if keys_in_a_row(s) >= 5 or max(len(q.group(0)) for q in re.finditer(r"(.)\1*", s)) >= 5:
                continue
            if any(self.fine_in(s, l) for l in self.S):
                return False
        return True


def keys_in_a_row(s):
    best = 1
    for d in (1, -1):
        run = 1
        for a, b in zip(s, s[1:]):
            hit = any(a in r and 0 <= r.index(a) + d < len(r) and r[r.index(a) + d] == b for r in ROWS)
            run = run + 1 if hit else 1
            best = max(best, run)
    return best


def write(l, common, words):
    body = "COMMON %d\n%s\nALL %d\n%s\n" % (len(common), "\n".join(common), len(words), "\n".join(words))
    open(os.path.join(OUT, "names_%s.txt" % l), "w", newline="\n").write(body)
    print("names_%s.txt: %d common, %d all" % (l, len(common), len(words)))
    return body


def main():
    src = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    raw, fr, bad = load(src)
    rnd = random.Random(2027)
    nick = [x.strip().lower() for x in open(os.path.join(src, "nick.txt"), errors="replace")]
    nick = [x for x in nick if len(x) <= 12 and 6 <= len(re.sub("[^a-z]", "", x))]
    rnd.shuffle(nick)
    lists, common, sounds, js = {}, {}, {}, {}
    for l in ("en", "es", "ru", "ja"):
        if "--lists" in sys.argv and [q for q in sys.argv if q in raw] and l not in sys.argv:
            continue # (only one: --lists ru)
        names, words = raw[l]
        c = [w for w in clean(fr[l], bad) if len(w) >= 4][:COMMON]
        a = clean(names, bad)
        # (words: the shorter ones first, they're the likelier parts of a name)
        w = sorted(clean(words, bad), key=len) if l != "ja" else clean(words, bad)
        if l == "ru":
            random.Random(1).shuffle(a) # (its own dice, so the pick's always the same)
            a = c + a[:80000]
        every = list(dict.fromkeys(c + a + w))
        full = every[:MOST]
        # (what's in the files: no rude ones, filled up with the next words)
        lists[l] = sorted([x for x in every[:MOST + 2000] if not rude(x)][:MOST])
        common[l] = sorted([x for x in clean(fr[l], bad)[:COMMON * 3] if len(x) >= 4 and not rude(x)][:COMMON])
        if "--lists" in sys.argv:
            # (only the .txt files; sounds.json stays as it is)
            write(l, common[l], lists[l])
            continue
        T = pair_table(full)
        extra = [re.sub("[^a-z]", "", x) for x in nick[:12000]] if l == "en" else []
        m, s, wt = train(full, T, [x for x in extra if len(x) >= 6], rnd)
        sounds[l] = (T, m, s, wt)
        js[l] = {"pairs": [int(round(x * 1000)) for x in T.ravel()], "m": [round(float(x), 5) for x in m], "s": [round(float(x), 5) for x in s], "w": [round(float(x), 5) for x in wt], "limit": LIMIT[l]}
        body = write(l, common[l], lists[l])
        print("names_%s.txt: %d (%d names, %d common words), %.2f MB, like %s" % (l, len(full), len(set(a) & set(full)), len(c), len(body) / 1e6, " ".join(rnd.sample(full, 7))))
    if "--lists" in sys.argv:
        return
    json.dump(js, open(os.path.join(OUT, "sounds.json"), "w"), separators=(",", ":"))
    open(os.path.join(OUT, "SOURCES.txt"), "w").write(SOURCES)
    if "--try" in sys.argv:
        c = Checker(lists, common, sounds)
        r, k = random_ones(1500, rnd)
        test = nick[20000:23000]
        q = lambda L: 100.0 * sum(c.gibberish(x) for x in L) / len(L)
        print("caught: random %.1f%%, mashing %.1f%%; real usernames stopped %.2f%%" % (q(r), q(k), q(test)))
        for l in lists:
            print("  in %s alone: random fine %.1f%%, mashing fine %.1f%%" % (l, 100 * np.mean([c.fine_in(x, l) for x in r[:500]]), 100 * np.mean([c.fine_in(x, l) for x in k[:500]])))
        print("stopped:", " ".join([x for x in test if c.gibberish(x)][:30]))
        # (for the self-test: the game's own one has to say the same)
        some = {x: c.gibberish(x) for x in TRY + r[:120] + k[:120]}
        os.makedirs(os.path.join(OUT, "..", "..", "tools"), exist_ok=True)
        json.dump(some, open(os.path.join(OUT, "..", "..", "tools", "names_try.json"), "w"), indent=0)
        for x in TRY:
            print(x, "NO" if c.gibberish(x) else "ok", end=" | ")
        print()


TRY = ["uagsiscsjg", "NameGa", "namo", "spiritB", "EntityVR", "Pickles", "FIN", "BOBBY", "asdfghjk", "qwertyui", "hjkdfsgh", "P1CKL3S", "Zorvex", "Kaelith", "xXSh4dowXx", "SKIBIDI", "JMANCURLY", "STYLEDSNAIL", "fjdksla",
       "Bonkolo", "gtagplayer", "dfgdfgdfg", "aaaaaaaa", "Sakura", "Takahashi", "Dmitri", "Aleksandr", "Shcherbakov", "Alejandro", "Guillermo", "Nakamura99", "MoonFox", "xxxsharkxxx", "Szymanski", "TESTFUZZ", "Hiroshima", "Volodya", "Mendoza"]
if __name__ == "__main__":
    main()
