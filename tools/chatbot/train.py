#!/usr/bin/env python3
"""Makes GUS's brain: a small free AI (SmolLM2-135M-Instruct, Apache 2.0) gets 4
new layers, 149 million parameters then, and learns to be GUS: the talks written
by hand (persona.txt), the ones a bigger AI wrote (make_talks.py), and a few
normal ones, so it doesn't forget how to talk.

    train.py BASE_FOLDER TALKS.jsonl OUT_FOLDER [minutes] [--everyday=FOLDER] [--slow=0.5]

The new layers start out doing nothing (their last step is all zeros), so before
the first lesson it answers exactly like the small AI did.
"""
import copy, glob, json, math, os, random, sys, time
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer
from patterns import practice
from talks import read_persona

HERE = os.path.dirname(os.path.abspath(__file__))
SYSTEM = "You are GUS."
NEW_AFTER = [6, 13, 20, 27]  # a new layer after each of these
args = [a for a in sys.argv[1:] if not a.startswith("--")]
opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
base, talks, out = args[:3]
MINUTES = float(args[3]) if len(args) > 3 else 60
torch.set_num_threads(int(os.environ.get("THREADS", "4")))
rng = random.Random(3)
torch.manual_seed(3)

# (on a CPU with AMX: big tables in bf16, attention is faster in normal numbers)
_attention = torch.nn.functional.scaled_dot_product_attention


def attention(q, k, v, *a, **kw):
    with torch.autocast("cpu", enabled=False):
        return _attention(q.float(), k.float(), v.float(), *a, **kw)


torch.nn.functional.scaled_dot_product_attention = attention

tk = AutoTokenizer.from_pretrained(base)
END = tk.convert_tokens_to_ids("<|im_end|>")


def grow(model):
    """The 4 new layers: each a copy of the one before it, adding nothing yet."""
    layers = list(model.model.layers)
    new = []
    for i, l in enumerate(layers):
        new.append((l, False))
        if i in NEW_AFTER:
            c = copy.deepcopy(l)
            c.self_attn.o_proj.weight.data.zero_()
            c.mlp.down_proj.weight.data.zero_()
            new.append((c, True))
    for i, (l, _) in enumerate(new):
        l.self_attn.layer_idx = i
    model.model.layers = torch.nn.ModuleList([l for l, _ in new])
    model.config.num_hidden_layers = len(new)
    if getattr(model.config, "layer_types", None):
        model.config.layer_types = ["full_attention"] * len(new)
    return [p for l, fresh in new if fresh for p in l.parameters()]


def sloppy(q):
    """How speech to text, or someone typing, might write it."""
    r = rng.random()
    if r < 0.12:
        q = q.lower()
    elif r < 0.24:
        q = "".join(c for c in q.lower() if c not in ".,!?'")
    elif r < 0.30:
        q = q.rstrip(".!?")
    if rng.random() < 0.07 and "us" not in q[-5:]:
        q = rng.choice(["Hey Gus, ", "Gus, ", "Hey, ", "So, ", "Um, "]) + (q[0].lower() + q[1:] if not q.startswith("I") else q)
    return q


def encode(turns, system=SYSTEM):
    """The tokens, and which of them it learns to say (its own words only)."""
    ids = tk("<|im_start|>system\n%s<|im_end|>\n" % system, add_special_tokens=False)["input_ids"]
    learn = [0] * len(ids)
    for i, t in enumerate(turns):
        if i % 2 == 0:
            p = tk("<|im_start|>user\n%s<|im_end|>\n<|im_start|>assistant\n" % t, add_special_tokens=False)["input_ids"]
            ids += p
            learn += [0] * len(p)
        else:
            p = tk(t, add_special_tokens=False)["input_ids"] + [END]
            nl = tk("\n", add_special_tokens=False)["input_ids"]
            ids += p + nl
            learn += [1] * len(p) + [0] * len(nl)
    return ids, learn


hand = read_persona(os.path.join(HERE, "persona.txt"))
lines = [[p.strip() for p in l.split(" || ")] for l in open(os.path.join(HERE, "more.txt"), encoding="utf-8").read().split("\n") if " || " in l]
more = [json.loads(l)["t"] for l in open(talks)]
everyday = []
if "everyday" in opts:
    import pyarrow.parquet as pq
    for f in glob.glob(opts["everyday"] + "/data/*train*.parquet"):
        for m in pq.read_table(f)["messages" if "messages" in pq.read_schema(f).names else "completion"].to_pylist():
            if isinstance(m, list) and len(m) >= 2:
                everyday.append([x["content"] for x in m if x["role"] != "system"][:6])
names = [n for n in open(os.path.join(HERE, "../../quest/data/names/names_en.txt")).read().split("\n")[1:12001] if 3 <= len(n) <= 8]
rng.shuffle(names)


def name_talk():
    n = rng.choice(names).capitalize()
    q, a = rng.choice([
        (["My name is %s.", "I'm %s.", "My name's %s!", "Call me %s.", "I am %s."],
         ["Nice to meet you, %s! I'm GUS.", "%s! Great name. It suits you, boss.", "Hi, %s! Can I still call you boss?", "%s! I'll remember that. Until my next nap."]),
        (["Say hi to %s.", "Say hello to my friend %s.", "This is my friend %s.", "%s is here too.", "Can you say hi to %s?"],
         ["Hi, %s! I'm GUS, the fun in fungus.", "Hello, %s! Any friend of the boss is a friend of mine.", "Hey, %s! Watch out for the lava."]),
        (["Do you know %s?", "Who is %s?", "Have you met %s?"],
         ["I don't know %s, boss. Are they nice?", "%s? Never met them. Do they like hats?", "No idea! Tell me about %s."])])
    return [rng.choice(q) % n, rng.choice(a) % n]


hand_one = [t for t in hand if len(t) == 2]
hand_long = [t for t in hand if len(t) > 2]
print("%d + %d talks by hand, %d by the bigger AI, %d normal ones" % (len(hand), len(lines), len(more), len(everyday)), flush=True)


def pick(t):
    return [rng.choice(w) for w in t]


def lesson():
    """One time through everything, in a new order and with new pairs."""
    one = []
    for t in hand_one:
        for q in t[0]:
            for a in rng.sample(t[1], min(2, len(t[1]))):
                one.append([q, a])
    one += [name_talk() for _ in range(200)] + [practice(rng) for _ in range(1900)]
    longer = [pick(t) for t in hand_long for _ in range(5)] + [list(t) for t in lines for _ in range(2)] + [list(t) for t in more]
    al = one + longer
    rng.shuffle(al)
    res = []
    while al:
        t = al.pop()
        # (half of them after something else was said, like in a real talk)
        while al and len(t) < 6 and rng.random() < 0.38:
            t = t + al.pop()
        res.append(encode([sloppy(x) if i % 2 == 0 else x for i, x in enumerate(t)]))
    res += [encode(t, "You are a helpful AI assistant named SmolLM, trained by Hugging Face") for t in rng.sample(everyday, min(len(everyday), len(res) // 14))]
    return [(i[:256], l[:256]) for i, l in res]


def batches(data, most=2200):
    # (lengths in steps of 32, and always as many as fit: the same few sizes all
    # the time, so the memory doesn't fill up with holes; about 7 GB)
    size = lambda d: (len(d[0]) + 31) // 32 * 32
    kinds = {}
    for d in data:
        kinds.setdefault(size(d), []).append(d)
    out = []
    for L, ds in kinds.items():
        rng.shuffle(ds)
        k = max(1, most // L)
        out += [ds[i:i + k] for i in range(0, len(ds), k)]
    rng.shuffle(out)
    return [(max(size(d) for d in b), b) for b in out]


model = AutoModelForCausalLM.from_pretrained(base, dtype=torch.float32)
probe = torch.tensor([encode(["Hi, how are you?"])[0]])
with torch.no_grad():
    before = model(probe).logits
# (a second time at school: he has them already)
again = model.config.num_hidden_layers > 30
fresh = [p for i in range(4) for p in model.model.layers[NEW_AFTER[i] + 1 + i].parameters()] if again else grow(model)
with torch.no_grad():
    after = model(probe).logits
total = sum(p.numel() for p in model.parameters())
print("parameters: {:,} ({:,} of them new); same answers as before: {}".format(total, sum(p.numel() for p in fresh), bool(torch.allclose(before, after, atol=1e-3))), flush=True)
ids = {id(p) for p in fresh}
slow = float(opts.get("slow", "1"))
opt = torch.optim.AdamW([{"params": fresh, "lr": 1.0, "k": 3e-4 * slow}, {"params": [p for p in model.parameters() if id(p) not in ids], "lr": 1.0, "k": 1.0e-4 * slow}],
    betas=(0.9, 0.98), weight_decay=0.01)
TRY = ["Hi, how are you?", "What's your name?", "Tell me a joke.", "Do you like pizza?", "Why do cats purr?", "I got a new hat today!", "What's the capital of Spain?", "Can you fly?", "I'm sad today.", "What is 3 plus 4?"]


@torch.no_grad()
def answer(q, most=48):
    model.eval()
    x = torch.tensor([encode([q])[0]])
    o = model.generate(x, max_new_tokens=most, do_sample=False, eos_token_id=END, pad_token_id=END, attention_mask=torch.ones_like(x))
    model.train()
    return tk.decode(o[0][x.shape[1]:], skip_special_tokens=True).strip()


t0 = time.time()
step, seen, avg, part = 0, 0, None, 0
model.train()
while time.time() - t0 < MINUTES * 60:
    part += 1
    for L, b in batches(lesson()):
        gone = (time.time() - t0) / (MINUTES * 60)
        if gone >= 1:
            break
        k = min(1, (step + 1) / 100) * (0.5 + 0.5 * math.cos(math.pi * gone)) + 0.02
        for g in opt.param_groups:
            g["lr"] = g["k"] * k
        x = torch.full((len(b), L), END)
        y = torch.full((len(b), L), -100)
        for r, (i, l) in enumerate(b):
            x[r, :len(i)] = torch.tensor(i)
            y[r, :len(i)] = torch.tensor([t if q else -100 for t, q in zip(i, l)])
        with torch.autocast("cpu", dtype=torch.bfloat16):
            h = model.model(input_ids=x, use_cache=False).last_hidden_state[:, :-1]
            t = y[:, 1:]
            keep = t != -100
            loss = torch.nn.functional.cross_entropy(model.lm_head(h[keep]).float(), t[keep])
        (loss / 2).backward()
        step += 1
        if step % 2 == 0:
            # (two batches for each step it takes)
            torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
            opt.step()
            opt.zero_grad(set_to_none=False)
        seen += int(x.numel())
        avg = loss.item() if avg is None else avg * 0.97 + loss.item() * 0.03
        if step % 50 == 0 or step in (5, 10, 20):
            print("%4.1f min  lesson %d  step %d  loss %.3f  %d tokens/s  %.1f GB" % ((time.time() - t0) / 60, part, step, avg, seen / (time.time() - t0),
                int(open("/proc/self/statm").read().split()[1]) * 4096 / 1e9), flush=True)
        if step % 250 == 0:
            print("   " + "\n   ".join(q + "  ->  " + answer(q) for q in rng.sample(TRY, 4)), flush=True)
            model.save_pretrained(out)
            tk.save_pretrained(out)
model.eval()
model.save_pretrained(out)
tk.save_pretrained(out)
print("DONE", step, "steps,", part, "lessons")
for q in TRY:
    print("  ", q, " -> ", answer(q))
