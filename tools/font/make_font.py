#!/usr/bin/env python3
"""(P2) Shroom Round: our own font for the Russian and Japanese letters, drawn
for the game next to Fredoka (which has English and Spanish): the same round
pen, the same heights, the same three thicknesses.

Every letter is a few pen strokes, written down below. Russian ones are in a box
from 0 to 1 (0 is the baseline, 1 the top; the widths are at the thin weight),
Japanese ones on a sheet of 100 x 100 (y goes down), like in a school book.

Needs fontTools, numpy and shapely. From the repo root:
    python3 tools/font/make_font.py [picture.png]
writes quest/data/fonts/ShroomRound-400.ttf, -600.ttf and -700.ttf.
"""
import os
import sys

import numpy as np
from shapely import affinity
from shapely.geometry import LineString, Point
from shapely.ops import unary_union

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "quest", "data", "fonts")
# how thick the pen is (Fredoka's stems), for Russian and for Japanese (more
# strokes in a letter, so thinner)
PEN = {400: 90, 600: 150, 700: 181}
PEN_JA = {400: 82, 600: 114, 700: 131}
XH = {400: 481, 600: 494, 700: 502} # small letters' height
SIDE = {"s": {400: 73, 600: 43, 700: 28}, "l": {400: 62, 600: 40, 700: 29}, "r": {400: 31, 600: 20, 700: 14}, "d": {400: 26, 600: 14, 700: 9}, "o": {400: 44, 600: 26, 700: 15}}


# ------------------------------------------------------------------- strokes
def curve(pts, steps=14):
    """through all the points (a centripetal Catmull-Rom spline)"""
    p = np.array(pts, float)
    if len(p) < 3:
        return p
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = [p[1]]
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        t0 = 0.0
        t1 = t0 + max(np.linalg.norm(b - a), 1e-6) ** 0.5
        t2 = t1 + max(np.linalg.norm(c - b), 1e-6) ** 0.5
        t3 = t2 + max(np.linalg.norm(d - c), 1e-6) ** 0.5
        for t in np.linspace(t1, t2, steps + 1)[1:]:
            a1 = (t1 - t) / (t1 - t0) * a + (t - t0) / (t1 - t0) * b
            a2 = (t2 - t) / (t2 - t1) * b + (t - t1) / (t2 - t1) * c
            a3 = (t3 - t) / (t3 - t2) * c + (t - t2) / (t3 - t2) * d
            b1 = (t2 - t) / (t2 - t0) * a1 + (t - t0) / (t2 - t0) * a2
            b2 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
            out.append((t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2)
    return np.array(out)


def L(*q, w=1.0):
    return (np.array(q, float).reshape(-1, 2), w)


def S(*q, w=1.0):
    return (curve(np.array(q, float).reshape(-1, 2)), w)


def A(cx, cy, rx, ry, a0=0, a1=360, w=1.0):
    t = np.radians(np.linspace(a0, a1, max(8, int(abs(a1 - a0) / 5))))
    return (np.c_[cx + rx * np.cos(t), cy + ry * np.sin(t)], w)


DOTS = ("dots",) # over the letter: Fredoka's two dots, and its breve
BREVE = ("breve",)


def foot(u):
    """the little foot under the right side of a letter"""
    return ("foot", u)


# how many times the pen, for each weight: small letters with a lot of bars above
# each other need thinner ones (Fredoka's e, s and B do that, too)
THIN = (0.9, 0.84, 0.77)
MIDDLE = (0.7, 0.57, 0.52)


# ------------------------------------------------------------------- Russian
# letter: (width at 400, how it grows with the pen, left and right side, strokes)
BAR = 0.88 # the bars in the middle are thinner
BIG = {
    "А": (678, .5, "dd", [L(0, 0, .5, 1, 1, 0), L(.14, .3, .86, .3, w=BAR)]),
    "Б": (500, .5, "so", [L(0, 0, 0, 1, .9, 1), L(0, .575, .55, .575, w=BAR), A(.6, .2875, .4, .2875, -90, 90), L(0, .575, .6, .575, w=BAR), L(0, 0, .6, 0)]),
    "В": (536, .4, "so", [L(0, 0, 0, 1), L(0, 1, .55, 1), A(.55, .765, .36, .235, -90, 90), L(0, .53, .6, .53, w=.8), A(.6, .265, .4, .265, -90, 90), L(0, 0, .6, 0)]),
    "Г": (455, .5, "sd", [L(0, 0, 0, 1, 1, 1)]),
    "Д": (680, .5, "oo", [L(.27, 1, .83, 1, .83, 0), S(.27, 1, .255, .55, .2, .22, .1, 0), L(0, 0, 1, 0), foot(0), foot(1)]),
    "Е": (494, .5, "so", [L(.95, 1, 0, 1, 0, 0, 1, 0), L(0, .51, .86, .51, w=BAR)]),
    "Ё": (494, .5, "so", [L(.95, 1, 0, 1, 0, 0, 1, 0), L(0, .51, .86, .51, w=BAR), DOTS]),
    "Ж": (800, 1.0, "dd", [L(.5, 0, .5, 1, w=.95), L(.02, 1, .36, .54, w=.95), L(0, 0, .36, .54, w=.95), L(.98, 1, .64, .54, w=.95), L(1, 0, .64, .54, w=.95), L(.36, .54, .64, .54, w=BAR)]),
    "З": (490, .5, "oo", [S(.03, .85, .2, .965, .46, 1, .76, .94, .9, .77, .78, .59, .5, .53), S(.5, .53, .84, .46, 1, .27, .85, .07, .48, 0, .18, .04, 0, .17), L(.34, .53, .5, .53, w=BAR)]),
    "И": (555, .55, "ss", [L(0, 1, 0, 0, 1, 1, 1, 0)]),
    "Й": (555, .55, "ss", [L(0, 1, 0, 0, 1, 1, 1, 0), BREVE]),
    "К": (480, .6, "sd", [L(0, 0, 0, 1), L(.97, 1, .3, .49), L(1, 0, .3, .49), L(0, .49, .3, .49, w=BAR)]),
    "Л": (590, .5, "ds", [L(.27, 1, 1, 1, 1, 0), S(.27, 1, .26, .55, .2, .2, .1, .045, 0, 0)]),
    "М": (687, .8, "ss", [L(0, 0, 0, 1, .5, .37, 1, 1, 1, 0)]),
    "Н": (541, .57, "ss", [L(0, 0, 0, 1), L(1, 0, 1, 1), L(0, .51, 1, .51, w=BAR)]),
    "О": (680, .15, "rr", [A(.5, .5, .5, .512)]),
    "П": (541, .57, "ss", [L(0, 0, 0, 1, 1, 1, 1, 0)]),
    "Р": (488, .6, "so", [L(0, 0, 0, 1), L(0, 1, .52, 1), A(.52, .7, .48, .3, -90, 90), L(0, .4, .52, .4)]),
    "С": (568, .4, "ro", [A(.6, .5, .6, .512, 49, 311)]),
    "Т": (588, .25, "dd", [L(0, 1, 1, 1), L(.5, 0, .5, 1)]),
    "У": (590, .7, "dd", [L(0, 1, .56, .34), L(1, 1, .56, .34), S(.56, .34, .43, .14, .28, .015, .08, 0)]),
    "Ф": (770, .6, "rr", [L(.5, -.04, .5, 1.04), A(.5, .51, .5, .345, w=(1, .95, .92))]),
    "Х": (573, 1.0, "dd", [L(0, 0, 1, 1), L(0, 1, 1, 0)]),
    "Ц": (600, .57, "sd", [L(0, 1, 0, 0, 1, 0), L(.87, 0, .87, 1), foot(1)]),
    "Ч": (510, .57, "ls", [L(1, 0, 1, 1), L(0, 1, 0, .69), A(.36, .69, .36, .25, 180, 270), L(.36, .44, 1, .44)]),
    "Ш": (770, 1.0, "ss", [L(0, 1, 0, 0, 1, 0, 1, 1, w=.95), L(.5, 0, .5, 1, w=.95)]),
    "Щ": (830, 1.0, "sd", [L(0, 1, 0, 0, 1, 0, w=.95), foot(1), L(.46, 0, .46, 1, w=.95), L(.92, 0, .92, 1, w=.95)]),
    "Ъ": (620, .5, "do", [L(0, 1, .25, 1, .25, 0, .67, 0), L(.25, .57, .67, .57, w=BAR), A(.67, .285, .33, .285, -90, 90)]),
    "Ы": (700, .9, "ss", [L(0, 1, 0, 0, .38, 0), L(0, .57, .38, .57, w=BAR), A(.38, .285, .27, .285, -90, 90), L(1, 0, 1, 1)]),
    "Ь": (490, .5, "so", [L(0, 1, 0, 0, .56, 0), L(0, .57, .56, .57, w=BAR), A(.56, .285, .44, .285, -90, 90)]),
    "Э": (568, .4, "or", [A(.4, .5, .6, .512, -131, 131), L(.4, .51, .97, .51, w=BAR)]),
    "Ю": (850, .8, "sr", [L(0, 0, 0, 1), L(0, .51, .33, .51, w=BAR), A(.665, .5, .335, .512)]),
    "Я": (505, .6, "ds", [L(1, 0, 1, 1), L(1, 1, .48, 1), A(.48, .71, .45, .29, 90, 270), L(1, .42, .48, .42, w=BAR), L(.56, .42, 0, 0)]),
}
SMALL = {
    "а": (480, .35, "rl", [A(.5, .5, .5, .515), L(1, 0, 1, 1)]),
    "б": (492, .1, "rr", [A(.5, .47, .5, .485), S(0, .47, .02, .88, .18, 1.2, .5, 1.33, .9, 1.42)]),
    "в": (420, .5, "lo", [L(0, 0, 0, 1), L(0, 1, .55, 1, w=THIN), A(.55, .765, .37, .235, -90, 90, w=THIN), L(0, .53, .6, .53, w=THIN), A(.6, .265, .4, .265, -90, 90, w=THIN), L(0, 0, .6, 0, w=THIN)]),
    "г": (350, .5, "ld", [L(0, 0, 0, 1, 1, 1)]),
    "д": (540, .5, "oo", [L(.27, 1, .82, 1, .82, 0), S(.27, 1, .25, .5, .2, .2, .1, 0), L(0, 0, 1, 0), foot(0), foot(1)]),
    "е": (490, .12, "ro", [A(.5, .5, .5, .515, 2, 315, w=(.92, .9, .87)), L(.02, .5, .98, .5, w=MIDDLE)]),
    "ё": (490, .12, "ro", [A(.5, .5, .5, .515, 2, 315, w=(.92, .9, .87)), L(.02, .5, .98, .5, w=MIDDLE), DOTS]),
    "ж": (640, 1.15, "dd", [L(.5, 0, .5, 1, w=.9), L(.02, 1, .36, .53, w=.9), L(0, 0, .36, .53, w=.9), L(.98, 1, .64, .53, w=.9), L(1, 0, .64, .53, w=.9), L(.36, .53, .64, .53, w=.8)]),
    "з": (390, .55, "oo", [S(.03, .86, .2, .97, .46, 1, .78, .945, .92, .77, .78, .59, .5, .53, w=THIN), S(.5, .53, .84, .47, 1, .27, .85, .06, .48, 0, .18, .03, 0, .15, w=THIN), L(.34, .53, .5, .53, w=THIN)]),
    "и": (445, .6, "ll", [L(0, 1, 0, 0, 1, 1, 1, 0)]),
    "й": (445, .6, "ll", [L(0, 1, 0, 0, 1, 1, 1, 0), BREVE]),
    "к": (395, .75, "ld", [L(0, 0, 0, 1), L(.97, 1, .32, .49), L(1, 0, .32, .49), L(0, .49, .32, .49, w=.8)]),
    "л": (470, .5, "dl", [L(.28, 1, 1, 1, 1, 0), S(.28, 1, .27, .55, .2, .2, .1, .045, 0, 0)]),
    "м": (560, .9, "ll", [L(0, 0, 0, 1, .5, .3, 1, 1, 1, 0, w=.97)]),
    "н": (435, .6, "ll", [L(0, 0, 0, 1), L(1, 0, 1, 1), L(0, .5, 1, .5, w=.85)]),
    "о": (492, .4, "rr", [A(.5, .5, .5, .515)]),
    "п": (435, .6, "ll", [L(0, 0, 0, 1, 1, 1, 1, 0)]),
    "р": (476, .25, "lr", [A(.5, .5, .5, .515), L(0, 1, 0, -.5)]),
    "с": (425, .5, "ro", [A(.6, .5, .6, .515, 49, 311)]),
    "т": (440, .3, "dd", [L(0, 1, 1, 1), L(.5, 0, .5, 1)]),
    "у": (472, .8, "dd", [L(0, 1, .52, .06), L(1, 1, .52, .06), S(.52, .06, .4, -.24, .26, -.44, .08, -.5)]),
    "ф": (660, .75, "rr", [L(.5, -.5, .5, 1.42), A(.5, .5, .5, .515, w=(1, .92, .87))]),
    "х": (421, 1.05, "dd", [L(0, 0, 1, 1), L(0, 1, 1, 0)]),
    "ц": (490, .6, "ld", [L(0, 1, 0, 0, 1, 0), L(.85, 0, .85, 1), foot(1)]),
    "ч": (415, .6, "ll", [L(1, 0, 1, 1), L(0, 1, 0, .72), A(.36, .72, .36, .28, 180, 270), L(.36, .44, 1, .44)]),
    "ш": (620, 1.1, "ll", [L(0, 1, 0, 0, 1, 0, 1, 1, w=.92), L(.5, 0, .5, 1, w=.92)]),
    "щ": (670, 1.1, "ld", [L(0, 1, 0, 0, 1, 0, w=.92), foot(1), L(.455, 0, .455, 1, w=.92), L(.91, 0, .91, 1, w=.92)]),
    "ъ": (510, .6, "do", [L(0, 1, .25, 1, .25, 0), L(.25, .61, .67, .61, w=THIN), A(.67, .305, .33, .305, -90, 90, w=THIN), L(.25, 0, .67, 0, w=THIN)]),
    "ы": (580, 1.05, "ll", [L(0, 1, 0, 0), L(0, .61, .38, .61, w=THIN), A(.38, .305, .28, .305, -90, 90, w=THIN), L(0, 0, .38, 0, w=THIN), L(1, 0, 1, 1)]),
    "ь": (405, .6, "lo", [L(0, 1, 0, 0), L(0, .61, .56, .61, w=THIN), A(.56, .305, .44, .305, -90, 90, w=THIN), L(0, 0, .56, 0, w=THIN)]),
    "э": (425, .5, "or", [A(.4, .5, .6, .515, -131, 131, w=(.95, .92, .88)), L(.4, .5, .97, .5, w=MIDDLE)]),
    "ю": (660, .95, "lr", [L(0, 0, 0, 1), L(0, .5, .33, .5, w=.85), A(.665, .5, .335, .515, w=(1, .95, .92))]),
    "я": (415, .7, "dl", [L(1, 0, 1, 1), L(1, 1, .48, 1, w=THIN), A(.48, .7, .47, .3, 90, 270, w=THIN), L(1, .4, .48, .4, w=THIN), L(.58, .42, 0, 0, w=(1, .95, .92))]),
}

# ------------------------------------------------------------------ Japanese
# strokes on a sheet of 100 x 100: ";" lifts the pen (or turns a corner)
HIRA = {
    "あ": "17,28 48,28 80,23;44,10 41,36 42,60 49,83;67,38 60,58 45,75 29,83 17,74 22,57 42,46 64,46 81,55 86,69 77,82 58,90",
    "い": "17,22 15,45 20,66 30,79 37,68;72,27 81,42 86,63",
    "う": "36,12 50,17 66,18;23,44 42,36 60,35 73,45 71,62 58,79 37,91",
    "え": "38,11 52,16 66,17;23,40 72,36;72,36 18,88;30,76 42,64 51,66 55,78 63,87 87,85",
    "お": "14,32 60,28;38,11 38,48 37,76 28,87 16,78 22,64 43,53 65,52 82,61 83,76 71,87 54,86;69,17 79,23 87,33",
    "か": "13,36 40,31 56,30 63,39 59,64 50,85 37,80;37,12 31,45 14,86;72,27 82,42 87,60",
    "き": "21,27 73,20;18,46 78,38;41,10 55,35 71,60;27,67 28,80 43,88 69,86",
    "く": "67,11 45,31 30,49 45,66 68,89",
    "け": "19,15 14,45 15,69 20,86 26,75;40,36 89,33;70,12 71,45 66,71 51,90",
    "こ": "25,23 50,21 75,24;20,62 23,77 41,84 82,81",
    "さ": "16,33 80,26;44,10 56,36 71,59;26,64 27,78 41,88 67,86",
    "し": "30,12 28,50 31,73 44,86 62,82 79,65",
    "す": "11,28 89,25;57,10 58,38 57,57 46,67 35,58 43,46 56,51 59,65 51,81 37,92",
    "せ": "10,43 91,36;71,14 72,38 69,58 56,60;31,18 31,55 33,77 45,86 77,84",
    "そ": "26,16 71,13;71,13 15,51;15,51 88,43;64,46 50,57 47,70 56,82 76,89",
    "た": "12,31 58,26;36,11 28,45 12,87;52,48 68,45 85,47;50,69 52,82 66,87 89,84",
    "ち": "14,30 81,25;43,10 27,59;27,59 46,47 66,45 82,57 79,74 62,86 37,89",
    "つ": "9,39 36,29 62,27 83,37 87,55 74,72 42,83",
    "て": "11,26 86,20;86,20 60,27 45,45 46,65 58,80 77,86",
    "と": "30,12 36,31 44,48;79,30 50,43 28,58 24,74 36,85 81,84",
    "な": "11,30 56,25;36,10 30,35 14,63;70,23 88,37;65,43 66,70 59,85 43,88 34,79 44,69 63,71 86,86",
    "に": "19,15 14,45 15,69 20,86 26,75;46,28 65,26 85,29;43,62 45,76 60,83 89,80",
    "ぬ": "19,20 25,47 38,77;54,12 48,45 33,73 19,81 11,69 18,48 40,32 66,31 85,45 88,65 77,82 63,86 54,78 63,69 79,75 92,88",
    "ね": "32,10 32,91;11,32 40,27;40,27 10,74;10,74 35,46 58,32 77,37 83,55 81,73 72,85 59,86 52,77 62,69 78,74 92,85",
    "の": "53,20 48,50 35,74 22,79 11,63 15,40 35,22 60,17 82,29 89,52 81,74 57,89",
    "は": "19,15 14,45 15,69 20,86 26,75;41,34 89,31;68,13 69,45 69,70 61,85 46,87 38,78 48,68 67,70 90,85",
    "ひ": "10,28 39,22;39,22 22,42 17,63 27,83 47,88 63,75 68,52 66,22;66,22 74,43 91,57",
    "ふ": "38,11 51,16 62,23;62,23 47,37 51,50 62,66 56,84 36,85;20,58 17,72 9,83;75,55 84,66 92,80",
    "へ": "7,62 28,39 37,34 47,40 93,77",
    "ほ": "19,15 14,45 15,69 20,86 26,75;43,20 86,18;42,43 88,41;67,19 68,48 68,71 60,85 46,87 38,78 47,69 66,71 90,86",
    "ま": "16,26 83,22;19,46 80,43;51,10 52,45 52,71 43,86 28,88 20,79 31,69 52,71 82,88",
    "み": "21,20 53,17;53,17 42,50 28,78 17,80 9,69 18,58 39,57 63,63 91,76;77,38 75,62 56,89",
    "む": "12,31 61,28;37,11 37,46 34,62 22,66 14,56 22,46 34,49 38,62 37,78 46,88 65,89 80,83 83,65;74,27 89,41",
    "め": "21,20 28,47 42,76;59,12 52,45 36,73 21,82 11,70 18,50 39,34 65,32 85,45 89,64 77,81 54,91",
    "も": "46,10 40,40 38,68 47,87 66,89 80,76 79,57;17,33 67,31;14,56 64,54",
    "や": "9,46 45,31 72,25 88,36 82,53 66,58 52,54;52,9 59,18 62,28;27,19 38,52 53,91",
    "ゆ": "18,19 13,48 17,75;17,75 25,46 45,28 68,27 87,41 84,60 66,72 46,65;59,10 63,42 58,71 39,92",
    "よ": "52,31 84,28;51,10 52,45 52,71 43,86 28,88 19,79 30,69 51,71 82,88",
    "ら": "37,11 52,16 65,22;29,31 25,50 22,67;22,67 40,50 62,46 79,56 77,74 60,86 35,90",
    "り": "28,14 23,38 25,59 32,50;69,12 75,40 69,68 44,91",
    "る": "26,17 71,15;71,15 16,65;16,65 42,46 66,43 83,56 82,74 67,87 45,89 35,80 44,70 57,73 63,86",
    "れ": "31,10 31,91;10,32 39,28;39,28 8,75;8,75 38,42 58,31 70,38 68,58 66,76 75,86 92,76",
    "ろ": "26,17 71,15;71,15 16,67;16,67 42,47 66,44 84,58 81,76 63,88 36,91",
    "わ": "31,10 31,91;10,32 39,28;39,28 8,75;8,75 36,47 62,36 84,46 87,63 75,79 50,88",
    "ゐ": "23,19 59,16;59,16 41,46 27,73 15,77 10,64 22,47 48,37 75,42 89,58 83,77 65,88 51,80 58,70 73,75 80,89",
    "ゑ": "28,11 66,9;66,9 23,42;23,42 47,29 70,33 76,46 63,57 47,55 47,46 60,47 52,62 10,89;24,80 35,70 42,85 54,71 62,86 74,72 91,89",
    "を": "19,24 73,20;45,9 35,34 18,57;18,57 40,45 52,50 54,69;86,39 58,49 35,64 33,79 47,87 81,86",
    "ん": "49,10 30,52 11,89;11,89 30,57 44,48 53,57 53,73 62,87 77,80 91,60",
}
KATA = {
    "ア": "12,20 85,20;85,20 73,38 57,49;49,38 47,62 36,78 21,89",
    "イ": "81,12 52,38 13,57;54,38 54,91",
    "ウ": "50,9 50,27;17,28 17,51;17,28 84,28;84,28 79,56 64,76 35,91",
    "エ": "18,23 82,23;50,23 50,79;9,80 91,80",
    "オ": "12,33 89,33;62,10 62,80;62,80 58,88 44,87;60,35 40,58 13,77",
    "カ": "14,33 83,33;83,33 80,62 74,83;74,83 69,88 55,86;45,10 42,44 34,68 13,89",
    "キ": "17,33 79,26;12,59 87,51;43,10 57,91",
    "ク": "39,10 29,31 11,52;36,24 80,24;80,24 72,52 54,75 23,91",
    "ケ": "31,10 24,34 9,55;28,31 91,31;64,31 60,58 50,76 30,91",
    "コ": "17,22 81,22;81,22 81,82;14,80 81,80",
    "サ": "9,33 91,33;31,11 31,58;70,11 70,42 62,70 35,91",
    "シ": "25,15 45,27;12,39 32,50;16,85 48,74 72,54 88,26",
    "ス": "18,20 76,20;76,20 58,53 37,73 11,88;55,57 88,88",
    "セ": "9,43 88,30;88,30 80,46 65,61;34,11 34,74;34,74 38,84 49,86 83,86",
    "ソ": "16,19 29,46;83,16 76,48 60,73 30,91",
    "タ": "40,9 29,31 11,51;36,24 81,24;81,24 72,53 54,76 23,92;33,46 64,65",
    "チ": "77,12 50,20 21,23;9,45 91,45;52,21 51,52 43,74 22,91",
    "ツ": "14,23 25,47;42,17 51,41;87,20 78,54 60,77 32,91",
    "テ": "21,17 79,17;8,42 92,42;51,42 47,68 25,91",
    "ト": "37,9 37,92;37,38 60,47 84,62",
    "ナ": "9,37 91,37;53,10 52,45 44,70 21,91",
    "ニ": "21,26 79,26;10,77 90,77",
    "ヌ": "17,19 78,19;78,19 66,52 44,75 14,90;30,40 55,56 80,79",
    "ネ": "51,8 51,23;15,26 81,26;81,26 52,52 11,69;51,53 51,92;62,53 88,71",
    "ノ": "78,13 68,46 47,71 16,89",
    "ハ": "33,21 27,48 9,78;66,19 79,46 91,78",
    "ヒ": "22,12 22,75;22,75 26,85 38,86 83,85;22,46 52,40 78,29",
    "フ": "14,21 84,21;84,21 76,54 58,76 26,91",
    "ヘ": "6,63 28,38 37,33 46,39 94,78",
    "ホ": "9,32 91,32;50,10 50,91;28,47 22,62 9,78;72,47 80,62 91,77",
    "マ": "9,23 89,23;89,23 74,46 50,68;32,50 50,68 65,89",
    "ミ": "23,14 50,18 79,28;25,41 50,45 75,54;14,70 50,76 84,88",
    "ム": "46,10 34,46 17,80;9,81 50,79 83,74;65,53 78,70 90,91",
    "メ": "77,11 66,43 45,70 13,91;23,34 52,51 81,75",
    "モ": "20,19 81,19;9,47 91,47;43,19 43,75;43,75 47,85 58,87 84,86",
    "ヤ": "8,40 87,27;87,27 78,45 63,58;32,11 51,92",
    "ユ": "21,24 73,24;73,24 67,78;8,79 92,79",
    "ヨ": "19,17 81,17;81,17 81,85;22,49 81,49;17,82 81,82",
    "ラ": "21,16 79,16;12,41 85,41;85,41 76,66 59,81 31,92",
    "リ": "26,14 26,56;75,11 75,46 68,72 42,92",
    "ル": "30,16 30,46 24,68 8,88;54,11 54,85;54,85 74,74 93,52",
    "レ": "23,11 23,85;23,85 58,70 88,41",
    "ロ": "16,21 84,21;84,21 84,83;84,83 16,83;16,83 16,21",
    "ワ": "15,20 15,47;15,20 86,20;86,20 80,54 62,76 32,92",
    "ヰ": "16,26 85,26;9,64 92,64;65,9 65,92;33,26 33,64",
    "ヱ": "18,19 81,19;81,19 70,34 52,44;49,33 49,80;8,81 92,81",
    "ヲ": "14,19 85,19;85,19 78,54 60,77 27,92;16,46 80,46",
    "ン": "15,19 39,36;16,85 52,73 75,52 89,24",
}
VOICED = {"が": "か", "ぎ": "き", "ぐ": "く", "げ": "け", "ご": "こ", "ざ": "さ", "じ": "し", "ず": "す", "ぜ": "せ", "ぞ": "そ", "だ": "た", "ぢ": "ち", "づ": "つ", "で": "て", "ど": "と", "ば": "は", "び": "ひ", "ぶ": "ふ", "べ": "へ", "ぼ": "ほ", "ゔ": "う",
          "ガ": "カ", "ギ": "キ", "グ": "ク", "ゲ": "ケ", "ゴ": "コ", "ザ": "サ", "ジ": "シ", "ズ": "ス", "ゼ": "セ", "ゾ": "ソ", "ダ": "タ", "ヂ": "チ", "ヅ": "ツ", "デ": "テ", "ド": "ト", "バ": "ハ", "ビ": "ヒ", "ブ": "フ", "ベ": "ヘ", "ボ": "ホ", "ヴ": "ウ", "ヷ": "ワ", "ヸ": "ヰ", "ヹ": "ヱ", "ヺ": "ヲ"}
HALF = {"ぱ": "は", "ぴ": "ひ", "ぷ": "ふ", "ぺ": "へ", "ぽ": "ほ", "パ": "ハ", "ピ": "ヒ", "プ": "フ", "ペ": "ヘ", "ポ": "ホ"}
LITTLE = {"ぁ": "あ", "ぃ": "い", "ぅ": "う", "ぇ": "え", "ぉ": "お", "っ": "つ", "ゃ": "や", "ゅ": "ゆ", "ょ": "よ", "ゎ": "わ", "ゕ": "か", "ゖ": "け", "ァ": "ア", "ィ": "イ", "ゥ": "ウ", "ェ": "エ", "ォ": "オ", "ッ": "ツ", "ャ": "ヤ", "ュ": "ユ", "ョ": "ヨ", "ヮ": "ワ", "ヵ": "カ", "ヶ": "ケ"}
# where the two little strokes (or the ring) go: up right, out of the letter's way
MARK_AT = {}
SIGNS = {"ー": "8,50 92,50", "、": "13,72 28,88", "「": "88,10 62,10;62,10 62,56", "」": "38,44 38,90;38,90 12,90", "・": "50,50 50,50"}


def pen(strokes, r):
    """strokes [(points, times)] in font units, with a round pen of radius r"""
    parts = []
    for pts, w in strokes:
        if len(pts) == 1 or np.allclose(pts, pts[0]):
            parts.append(Point(pts[0]).buffer(r * w, 24))
        else:
            parts.append(LineString(pts).buffer(r * w, 24, cap_style="round", join_style="round"))
    return unary_union(parts)


def russian(ch, weight):
    big = ch in BIG
    width, grow, sides, strokes = (BIG if big else SMALL)[ch]
    p = PEN[weight]
    W = width + grow * (p - 90)
    top = 690.0 if big else float(XH[weight])

    def f(q, w):
        # (a thinner stroke's outside is where a thick one's would be)
        r = p * w / 2.0
        return np.c_[r + q[:, 0] * (W - 2 * r), -10 + r + q[:, 1] * (top + 10 - 2 * r)]

    parts = []
    for q in strokes:
        if q[0] is None or not isinstance(q[0], str):
            w = q[1][(400, 600, 700).index(weight)] if isinstance(q[1], tuple) else q[1]
            parts.append(pen([(f(q[0], w), w)], p / 2.0))
        elif q[0] == "foot":
            x = f(np.array([[q[1], 0.0]]), 1.0)[0]
            parts.append(pen([(np.array([x, [x[0], -10 - (118 if big else 108) + p * 0.44]]), 0.88)], p / 2.0))
        elif q[0] == "dots":
            R = p * 0.5 if weight == 400 else p * 0.44
            for d in (-1, 1):
                parts.append(Point(W / 2 + d * (R + 28 + (p - 90) * 0.04), top + 62 - (p - 90) * 0.12 + R).buffer(R, 24))
        elif q[0] == "breve":
            t = np.radians(np.linspace(200, 340, 24))
            r = p * 0.36
            c = np.c_[W / 2 + 118 * np.cos(t), top + 62 - (p - 90) * 0.18 + r + 92 + 92 * np.sin(t)]
            parts.append(LineString(c).buffer(r, 24))
    shape = unary_union(parts)
    kind = ["l" if s == "s" and not big else s for s in sides]
    ls, rs = SIDE[kind[0]][weight], SIDE[kind[1]][weight]
    return affinity.translate(shape, ls, 0), int(round(ls + W + rs))


# the Japanese sheet: 100 = SHEET units, its middle at MID
SHEET = 900.0
MID = 345.0


def sheet(text):
    out = []
    for s in text.split(";"):
        q = [tuple(map(float, x.split(","))) for x in s.split()]
        out.append(curve(np.array(q)))
    return out


def to_units(q, scale=1.0, dx=0.0, dy=0.0):
    k = SHEET / 100.0
    return np.c_[(50 + (q[:, 0] - 50) * scale + dx) * k, MID - ((q[:, 1] - 50) * scale + dy) * k]


def japanese(ch, weight):
    r = PEN_JA[weight] / 2.0
    base = VOICED.get(ch, HALF.get(ch, LITTLE.get(ch, ch)))
    text = HIRA.get(base) or KATA.get(base) or SIGNS.get(base)
    if ch == "。":
        c = Point(to_units(np.array([[22.0, 79.0]]))[0])
        return space(c.buffer(70 + r * 0.62, 24).difference(c.buffer(70 - r * 0.62, 24)), 520, 44)
    q = sheet(text)
    if ch in LITTLE:
        return space(pen([(to_units(s, 0.74, 0.0, 12.0), 0.92) for s in q], r), 0, 60, 640)
    if ch in SIGNS:
        shape = pen([(to_units(s), 1.6 if ch == "・" else (1.0 if ch != "、" else 1.05)) for s in q], r)
        return space(shape, 520 if ch in "、「」" else 0, 44, 520 if ch == "・" else 0)
    parts = []
    if ch in VOICED or ch in HALF:
        # the letter a bit to the left and smaller, so the mark has a place
        q2 = [(to_units(s, 0.95, -3.0, 2.5), 0.96) for s in q]
        body = pen(q2, r)
        mx, my = MARK_AT.get(base, (0, 0))
        if ch in VOICED:
            mark = [to_units(np.array(m, float) + [mx, my]) for m in ([[77, 5], [83, 17]], [[90, 1], [96, 13]])]
            clear = pen([(m, 0.80) for m in mark], r)
        else:
            c = Point(to_units(np.array([[87.0 + mx, 10.0 + my]]))[0])
            ring = c.buffer(66 + r * 0.6, 24)
            clear = ring.difference(c.buffer(66 - r * 0.6, 24))
        # (air around the mark: the letter's strokes stop before it)
        body = body.difference((ring if ch in HALF else clear).buffer(r * 0.42))
        # (a crumb cut off that way goes, too)
        if body.geom_type == "MultiPolygon":
            big = max(g.area for g in body.geoms)
            body = unary_union([g for g in body.geoms if g.area > r * r * 2.2])
        return space(body.union(clear), 0, 34)
    return space(pen([(to_units(s), 1.0) for s in q], r), 0, 40)


def space(shape, fixed, side, least=700):
    """moves the letter to its place, with air on both sides"""
    x0, _, x1, _ = shape.bounds
    adv = fixed if fixed else max(least, x1 - x0 + 2 * side)
    return affinity.translate(shape, (adv - (x1 - x0)) / 2 - x0, 0), int(round(adv))


# --------------------------------------------------------------- the font file
def letters():
    out = list(BIG) + list(SMALL)
    out += [chr(c) for c in range(0x3041, 0x3097)] + [chr(c) for c in range(0x30A1, 0x30FB)] + ["・", "ー", "、", "。", "「", "」"]
    return out


def glyph(ch, weight):
    return russian(ch, weight) if ch in BIG or ch in SMALL else japanese(ch, weight)


def draw(shape):
    from fontTools.pens.ttGlyphPen import TTGlyphPen
    p = TTGlyphPen(None)
    for g in getattr(shape, "geoms", [shape]):
        for k, ring in enumerate([g.exterior] + list(g.interiors)):
            q = np.array(ring.simplify(0.7).coords)[:-1]
            area = np.sum(q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1])
            if (area > 0) == (k == 0): # outside clockwise, holes the other way
                q = q[::-1]
            q = np.round(q).astype(int)
            p.moveTo(tuple(map(int, q[0])))
            for c in q[1:]:
                p.lineTo(tuple(map(int, c)))
            p.closePath()
    return p.glyph()


def build(weight):
    from fontTools.fontBuilder import FontBuilder
    all_ = letters()
    names = {ch: "uni%04X" % ord(ch) for ch in all_}
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder([".notdef", "space"] + [names[c] for c in all_])
    fb.setupCharacterMap({**{ord(c): names[c] for c in all_}, 32: "space", 0x3000: "space"})
    glyphs, adv = {}, {".notdef": (500, 0), "space": (260, 0)}
    from fontTools.pens.ttGlyphPen import TTGlyphPen
    glyphs[".notdef"] = glyphs["space"] = TTGlyphPen(None).glyph()
    for ch in all_:
        shape, a = glyph(ch, weight)
        glyphs[names[ch]] = draw(shape)
        adv[names[ch]] = (a, int(round(shape.bounds[0])))
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(adv)
    fb.setupHorizontalHeader(ascent=974, descent=-236)
    style = {400: "Regular", 600: "SemiBold", 700: "Bold"}[weight]
    fb.setupNameTable({"familyName": "Shroom Round", "styleName": style, "uniqueFontIdentifier": "ShroomRound-%s P2" % style, "fullName": "Shroom Round " + style, "psName": "ShroomRound-" + style, "version": "Version 2.000",
                       "copyright": "Shroom Round, the Shroom Scramble font: drawn for the game with tools/font/make_font.py"})
    fb.setupOS2(sTypoAscender=974, sTypoDescender=-236, sTypoLineGap=0, usWinAscent=1000, usWinDescent=300, usWeightClass=weight, sxHeight=500, sCapHeight=700)
    fb.setupPost()
    # (always the same file for the same letters)
    fb.font["head"].created = fb.font["head"].modified = 3881952000
    fb.font.recalcTimestamp = False
    path = os.path.join(OUT, "ShroomRound-%d.ttf" % weight)
    fb.save(path)
    return path, len(all_)


def picture(path):
    from PIL import Image, ImageDraw, ImageFont
    f = {w: ImageFont.truetype(os.path.join(OUT, "ShroomRound-%d.ttf" % w), 74) for w in (400, 600, 700)}
    small = ImageFont.truetype(os.path.join(OUT, "Fredoka.ttf"), 40)
    small.set_variation_by_axes([600, 100])
    rows = [("RUSSIAN", ["".join(BIG)[:17], "".join(BIG)[17:], "".join(SMALL)[:17], "".join(SMALL)[17:]])]
    h = [chr(c) for c in range(0x3041, 0x3097)]
    k = [chr(c) for c in range(0x30A1, 0x30FB)]
    cut = lambda q: ["".join(q[i:i + 17]) for i in range(0, len(q), 17)]
    rows += [("HIRAGANA", cut(h)), ("KATAKANA AND SIGNS", cut(k + list("ー、。「」・")))]
    n = sum(len(r[1]) for r in rows)
    im = Image.new("RGB", (1640, 60 + n * 96 + len(rows) * 66), "#fff4dc")
    d = ImageDraw.Draw(im)
    y = 24
    for name, lines in rows:
        d.text((40, y), name, font=small, fill="#c0392b")
        y += 60
        for q in lines:
            for i, ch in enumerate(q):
                d.text((40 + i * 92 + 40, y + 44), ch, font=f[700], fill="#2a1640", anchor="mm")
            y += 96
        y += 6
    im.crop((0, 0, 1640, y + 10)).save(path)


if __name__ == "__main__":
    for w in (400, 600, 700):
        p, n = build(w)
        print(os.path.basename(p), n, "letters", os.path.getsize(p) // 1024, "KB")
    if len(sys.argv) > 1:
        picture(sys.argv[1])
