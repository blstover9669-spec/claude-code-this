#!/usr/bin/env python3
"""REAL SCRAMBLE (SteamVR copy): the pond's fish, from Khronos' BarramundiFish
(CC0, glTF-Sample-Assets). Its pictures made smaller, its body 1 long with its
nose to -Z, ready for build_map.gd.
Usage: python3 -I tools/real/make_fish.py BarramundiFish.glb <pictures folder> <out>
"""
import io
import json
import struct
import sys

import numpy as np
from PIL import Image

src, pics, out = sys.argv[1:4]
b = open(src, "rb").read()
n = struct.unpack("<I", b[12:16])[0]
j = json.loads(b[20:20 + n])
raw = b[20 + n + 8:]


def view(i):
    v = j["bufferViews"][i]
    return raw[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]


def acc(i):
    a = j["accessors"][i]
    k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    t = {5126: np.float32, 5123: np.uint16, 5125: np.uint32}[a["componentType"]]
    return np.frombuffer(view(a["bufferView"])[a.get("byteOffset", 0):], t, a["count"] * k).reshape(-1, k)


p = j["meshes"][0]["primitives"][0]
at = p["attributes"]
P, N, T, UV, I = acc(at["POSITION"]).astype(np.float64), acc(at["NORMAL"]).astype(np.float64), acc(at["TANGENT"]).astype(np.float64), acc(at["TEXCOORD_0"]).astype(np.float64), acc(p["indices"]).reshape(-1, 3).astype(np.int64)
# its head is on the left of its picture
head = P[UV[:, 0] < 0.08][:, 2].mean()
if head > 0:
    P, N, T = P * [-1, 1, -1], N * [-1, 1, -1], T * [-1, 1, -1, 1]
L = P[:, 2].max() - P[:, 2].min()
mid = np.array([0, P[:, 1].min() * 0.5 + P[:, 1].max() * 0.42, (P[:, 2].max() + P[:, 2].min()) / 2])
P = (P - mid) / L
print("fish: %d points, %d triangles, head at %s, size %s" % (len(P), len(I), "-Z", (P.max(0) - P.min(0)).round(3)))
im = [Image.open(io.BytesIO(view(j["images"][k]["bufferView"]))).convert("RGB").resize((1024, 1024), Image.LANCZOS) for k in range(3)]
im[0].save(pics + "/fish_a.webp", "WEBP", quality=86, method=4)
nn, r = np.array(im[2]), np.array(im[1])
Image.fromarray(np.dstack([nn[:, :, 0], nn[:, :, 1], r[:, :, 1]])).save(pics + "/fish_n.webp", "WEBP", quality=86, method=4)
np.savez(out, p=P, n=N, t=T, uv=UV, i=I)
