#!/usr/bin/env python3
"""A taught brain (train.py's folder) -> the file GUS runs on (pc/brain.py):
    export.py FOLDER OUT.brain"""
import json, struct, sys
import numpy as np
from safetensors import safe_open

folder, out = sys.argv[1:3]
c = json.load(open(folder + "/config.json"))
rope = c.get("rope_theta") or (c.get("rope_parameters") or {}).get("rope_theta")
tables, data, at, total, worst = [], [], 0, 0, 0.0
with safe_open(folder + "/model.safetensors", "pt") as f:
    for name in f.keys():
        if name == "lm_head.weight":
            continue  # (the same table as embed_tokens)
        w = f.get_tensor(name).float().numpy()
        total += w.size
        if w.ndim == 2:
            scale = np.abs(w).max(1) / 127
            scale[scale == 0] = 1
            q = np.clip(np.round(w / scale[:, None]), -127, 127).astype("i1")
            worst = max(worst, float(np.sqrt(((q * scale[:, None] - w) ** 2).mean() / (w ** 2).mean())) if w.any() else 0)
            b, kind = scale.astype("<f4").tobytes() + q.tobytes(), "row8"
        else:
            b, kind = w.astype("<f4").tobytes(), "f32"
        tables.append([name, list(w.shape), kind, at])
        data.append(b)
        at += len(b)
head = json.dumps({"name": "GUS", "parameters": total, "config": {**{k: c[k] for k in ("hidden_size", "num_hidden_layers", "num_attention_heads", "num_key_value_heads", "rms_norm_eps")}, "rope_theta": rope}, "tables": tables}).encode()
with open(out, "wb") as f:
    f.write(b"GUS1" + struct.pack("<I", len(head)) + head)
    for b in data:
        f.write(b)
print("{:,} parameters, {:.0f} MB, rounding off by {:.2%} at most".format(total, (at + len(head)) / 1e6, worst))
