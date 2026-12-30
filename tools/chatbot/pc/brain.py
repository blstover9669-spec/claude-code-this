"""GUS's brain: 149 million numbers and the math to talk with them (numpy only).

A brain file: how it's built (json), then all its numbers. The big tables are
kept as whole numbers from -127 to 127 with one scale for each row, so the file
is about 150 MB."""
import json
import struct

import numpy as np
from tokenizers import Tokenizer

MOST = 1024  # tokens it can keep in mind at once
SYSTEM = "You are GUS."


class Brain:
    def __init__(self, file, words):
        self.tk = Tokenizer.from_file(words)
        with open(file, "rb") as f:
            assert f.read(4) == b"GUS1", "not a brain file"
            head = json.loads(f.read(struct.unpack("<I", f.read(4))[0]))
            start = f.tell()
            c = self.c = head["config"]
            self.t = {}
            for name, shape, kind, at in head["tables"]:
                f.seek(start + at)
                n = int(np.prod(shape))
                if kind == "row8":
                    scale = np.frombuffer(f.read(4 * shape[0]), "<f4")[:, None]
                    self.t[name] = np.frombuffer(f.read(n), "i1").reshape(shape).astype(np.float32) * scale
                else:
                    self.t[name] = np.frombuffer(f.read(4 * n), "<f4").reshape(shape)
        self.parameters = head["parameters"]
        self.name = head.get("name", "GUS")
        self.L, self.H, self.KV = c["num_hidden_layers"], c["num_attention_heads"], c["num_key_value_heads"]
        self.D = c["hidden_size"] // self.H
        f = 1.0 / c["rope_theta"] ** (np.arange(0, self.D, 2) / self.D)
        a = np.outer(np.arange(MOST), f)
        a = np.concatenate([a, a], 1)
        self.cos, self.sin = np.cos(a).astype(np.float32), np.sin(a).astype(np.float32)
        self.K = np.zeros((self.L, self.KV, MOST, self.D), np.float32)
        self.V = np.zeros_like(self.K)
        # (each layer's tables, ready to multiply)
        self.lay = []
        for i in range(self.L):
            g = lambda n: self.t["model.layers.%d.%s.weight" % (i, n)]
            self.lay.append((g("input_layernorm"), g("self_attn.q_proj").T.copy(), g("self_attn.k_proj").T.copy(), g("self_attn.v_proj").T.copy(),
                g("self_attn.o_proj").T.copy(), g("post_attention_layernorm"), g("mlp.gate_proj").T.copy(), g("mlp.up_proj").T.copy(), g("mlp.down_proj").T.copy()))
        self.emb = self.t["model.embed_tokens.weight"]
        self.last = self.t["model.norm.weight"]
        self.t = None
        self.end = self.tk.token_to_id("<|im_end|>")
        self.n = 0
        self.rng = np.random.default_rng()
        self.forget()

    def _norm(self, x, w):
        return x / np.sqrt((x * x).mean(-1, keepdims=True) + self.c["rms_norm_eps"]) * w

    def _turn(self, x, at):
        """Where in the talk each one stands (rotary positions)."""
        h = self.D // 2
        y = np.concatenate([-x[..., h:], x[..., :h]], -1)
        return x * self.cos[at] + y * self.sin[at]

    def read(self, ids):
        """Reads these tokens; how likely each word is to come next."""
        T, s = len(ids), self.n
        e = s + T
        at = np.arange(s, e)
        x = self.emb[ids]
        per = self.H // self.KV
        for i, (n1, q, k, v, o, n2, gate, up, down) in enumerate(self.lay):
            h = self._norm(x, n1)
            Q = self._turn((h @ q).reshape(T, self.H, self.D).swapaxes(0, 1), at).reshape(self.KV, per, T, self.D)
            self.K[i, :, s:e] = self._turn((h @ k).reshape(T, self.KV, self.D).swapaxes(0, 1), at)
            self.V[i, :, s:e] = (h @ v).reshape(T, self.KV, self.D).swapaxes(0, 1)
            a = Q @ self.K[i, :, None, :e].swapaxes(-1, -2) / np.float32(self.D ** 0.5)
            if T > 1:
                a[..., np.arange(e)[None, :] > at[:, None]] = -1e9
            a = np.exp(a - a.max(-1, keepdims=True))
            a /= a.sum(-1, keepdims=True)
            x = x + (a @ self.V[i, :, None, :e]).reshape(self.H, T, self.D).swapaxes(0, 1).reshape(T, -1) @ o
            h = self._norm(x, n2)
            g = h @ gate
            x = x + (g / (1 + np.exp(-np.clip(g, -60, 60))) * (h @ up)) @ down
        self.n = e
        return self.emb @ self._norm(x[-1], self.last)

    def ids(self, text):
        return self.tk.encode(text, add_special_tokens=False).ids

    def forget(self):
        """A new talk."""
        self.n = 0
        self.talk = []
        self.read(self.ids("<|im_start|>system\n%s<|im_end|>\n" % SYSTEM))

    def recall(self, talk):
        """Back into a talk from before: [said, answer, said, answer...]."""
        self.forget()
        for i in range(0, len(talk) - 1, 2):
            self.read(self.ids("<|im_start|>user\n%s<|im_end|>\n<|im_start|>assistant\n%s<|im_end|>\n" % (talk[i], talk[i + 1])))
            self.talk += talk[i:i + 2]

    def answer(self, said, heat=0.55, top=0.85, most=56, fine=None):
        """What GUS says to that. fine(text): may he say it? (a few tries)"""
        ask = self.ids("<|im_start|>user\n%s<|im_end|>\n<|im_start|>assistant\n" % said)
        if self.n + len(ask) + most + 8 > MOST - 8 or len(self.talk) > 12:
            # (too much to keep in mind: only the last two things said)
            self.recall(self.talk[-4:])
        start = self.n
        first = self.read(ask)
        after = self.n
        lately = set()
        for t in self.talk[1::2][-3:]:
            lately.update(self.ids(t))
        text = ""
        for tries in range(6):
            self.n = after
            p, got = first, []
            for _ in range(most):
                l = p.astype(np.float64)
                for g in lately:
                    l[g] -= 0.1
                # (never the same three pieces of words twice)
                for i in range(len(got) - 2):
                    if got[i:i + 2] == got[-2:]:
                        l[got[i + 2]] -= 50
                l /= heat + 0.08 * tries
                k = np.argpartition(-l, 40)[:40]
                k = k[np.argsort(-l[k])]
                w = np.exp(l[k] - l[k[0]])
                w /= w.sum()
                w[np.cumsum(w) - w > top] = 0
                g = int(self.rng.choice(k, p=w / w.sum()))
                if g == self.end:
                    break
                got.append(g)
                p = self.read([g])
            text = self.tk.decode(got).strip()
            if text and (fine is None or fine(text)) and text not in self.talk[1::2][-4:]:
                break
        else:
            if fine is not None and not fine(text):
                text = "Oops, my words came out soggy. Ask me again, boss!"
        # (as if he'd said just that)
        self.n = start
        self.read(ask + self.ids(text) + [self.end] + self.ids("\n"))
        self.talk += [said, text]
        return text
