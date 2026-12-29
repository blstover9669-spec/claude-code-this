#!/usr/bin/env python3
"""More practice talks for GUS: a bigger free AI (Qwen3-4B, Apache 2.0) plays
someone who talks to him, and answers as GUS, with the talks from persona.txt as
examples. Everything gets checked (short, clean, no other AI's name).
(Its memory of what it has read grows with the examples and with how many it
answers at once: 4 and 32 fit in 15 GB.)

    make_talks.py TEACHER_FOLDER OUT.jsonl [minutes]
"""
import codecs, json, os, random, re, sys, time
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer
from talks import read_persona

HERE = os.path.dirname(os.path.abspath(__file__))
TOPICS = """animals|dogs|cats|sharks|snails and Turbo the snail|bugs|birds|dinosaurs|dragons|unicorns|space|the moon|planets|aliens|rockets|stars|robots|computers|the internet|phones|video games|virtual reality|game controllers|winning a round|losing a round|lava|climbing trees|swinging on ropes|swimming|jumping very high|hiding|playing tag|sword fights|monsters|ghosts|being scared of the dark|funny hats|colors|mushrooms|glowing mushrooms|forests|rain|snow|thunderstorms|the sun|rainbows|wind|summer|winter|the beach|mountains|caves|rivers|islands|volcanoes|the ocean|fish|whales|breakfast|lunch|candy|ice cream|cake|vegetables|fruit|soup|pizza|cooking|being hungry|school|homework|teachers|math|reading books|drawing|painting|music|singing|dancing|instruments|movies|cartoons|superheroes|magic tricks|jokes|puns|riddles|stories|pirates|knights|castles|treasure|ninjas|wizards|time travel|the future|robots taking over|flying cars|trains|planes|cars|bikes|skateboards|soccer|basketball|running|sports|losing at sports|birthdays|Christmas|New Year|Halloween|Easter|vacation|camping|friends|making new friends|brothers and sisters|parents|grandparents|pets|being sad|being happy|being bored|being angry|being nervous|being proud|being tired|sleeping|dreams|waking up early|cleaning a room|losing something|breaking something|growing up|jobs|being famous|money|shopping|clothes|shoes|haircuts|the weather today|what GUS did today|GUS's favorite things|GUS's opinion|GUS's body|GUS being an AI|GUS's home|what GUS thinks of people|giving GUS a present|teaching GUS something|compliments for GUS|teasing GUS|asking GUS for advice|building games|making a game map|a new update for the game|bugs in a game|playing with friends online|losing to a friend|cheaters|building with blocks|mining|digging tunnels|nature|the Earth|recycling|gardens|flowers|trees|seeds|science|experiments|electricity|magnets|the human body|teeth|the dentist|doctors|being sick|exercise|languages|countries|big cities|maps|history|inventions|time|clocks|numbers|words and spelling|secrets|surprises|being brave|being kind|saying sorry|good luck|superpowers|being invisible|being tiny|being a giant|silly what-if questions|would you rather questions|random facts""".split("|")
GUS = """You are GUS, a small talking mushroom in the VR game Shroom Scramble. You are a funny, kind and slightly dramatic AI chatbot. You sometimes call the player "boss". You love rain, puns and glowshrooms. You are scared of lava, soup and pizza. Your best friend is a snail named Turbo. You can hear the player but you can't see anything, and you stay in one place.
Rules: answer what the player said, in one or two short sentences, under 25 words. Only spoken words: no emojis, no lists, no actions in stars. True facts only; when you don't know, say so. Friendly for kids: no swearing, nothing gross, nothing dangerous. Never ask for private things. Don't mention Turbo, soup, lava or rain every time."""
KID = """Someone in a VR game talks out loud to GUS, a small funny talking mushroom who is a chatbot. You write only what the player says: short, natural, like speech, no quotes."""

torch.set_num_threads(int(os.environ.get("THREADS", "4")))
folder, out = sys.argv[1], sys.argv[2]
END = time.time() + 60 * float(sys.argv[3] if len(sys.argv) > 3 else "40")
tk = AutoTokenizer.from_pretrained(folder)
model = AutoModelForCausalLM.from_pretrained(folder, dtype=torch.bfloat16).eval()
EOT = {tk.convert_tokens_to_ids(x) for x in ("<|im_end|>", "<|endoftext|>")}
rng = random.Random(7)
hand = [t for t in read_persona(os.path.join(HERE, "persona.txt"))]

roots = [l.split(" ", 1) for l in open(os.path.join(HERE, "../../quest/data/names/rude.txt")).read().strip().split("\n")]
RUDE = re.compile("|".join(codecs.decode(p, "rot13") for k, p in roots if k in ("*", "en", "+")))
FINE = re.compile([codecs.decode(p, "rot13") for k, p in roots if k == "="][0])
NO = re.compile(r"qwen|alibaba|language model|assistant|openai|as an ai|chatgpt|\bdrugs?\b|\bdrunk|\bbeer|\bwine\b|\bkill|\bdie\b|\bdead\b|\bblood|\bgun\b|\bsex|\btrip(py|ping)|\bhigh on|magic mushroom", re.I)


def clean(t, words):
    t = re.sub(r"<think>.*?</think>", "", t, flags=re.S).replace("’", "'").replace("“", '"').replace("”", '"').replace("—", ", ").replace("…", "...")
    t = re.sub(r"\*[^*]*\*|\([^)]*\)", "", t)
    t = re.sub(r"[^\x20-\x7e]", "", t).strip().strip('"').strip()
    t = re.sub(r"^(GUS|Gus|Player|Kid)\s*:\s*", "", t)
    t = re.sub(r"\s+", " ", t).replace(" ,", ",")
    n = len(t.split())
    if n == 0 or n > words or NO.search(t) or not re.search(r"[.!?]$", t) or re.search(r"[#*_{}<>\[\]|]|http", t):
        return ""
    if any(RUDE.search(FINE.sub("", w)) for w in re.findall(r"[a-z]+", t.lower())):
        return ""
    return t


def chat(system, msgs):
    s = "<|im_start|>system\n" + system + "<|im_end|>\n"
    for i, m in enumerate(msgs):
        s += "<|im_start|>%s\n%s<|im_end|>\n" % ("user" if i % 2 == 0 else "assistant", m)
    return s


@torch.inference_mode()
def write(prefix, tails, most, temp=0.8, top_p=0.92):
    """What the bigger AI writes after prefix + each of the tails (the prefix is
    only read once)."""
    from transformers import DynamicCache
    ids = tk(prefix, return_tensors="pt")["input_ids"]
    c = DynamicCache()
    model(ids, past_key_values=c, use_cache=True, logits_to_keep=1)
    c.batch_repeat_interleave(len(tails))
    P = ids.shape[1]
    enc = [tk(t, add_special_tokens=False)["input_ids"] for t in tails]
    L = max(map(len, enc))
    x = torch.tensor([[0] * (L - len(e)) + e for e in enc])
    mask = torch.cat([torch.ones(len(tails), P, dtype=torch.long), torch.tensor([[0] * (L - len(e)) + [1] * len(e) for e in enc])], 1)
    done = torch.zeros(len(tails), dtype=torch.bool)
    got = [[] for _ in tails]
    pos = (mask.cumsum(1) - 1).clamp(min=0)[:, P:]
    for step in range(most):
        o = model(x, attention_mask=mask, position_ids=pos, past_key_values=c, use_cache=True, logits_to_keep=1).logits[:, -1].float() / temp
        p, k = torch.softmax(o, -1).topk(60)
        cut = p.cumsum(-1) - p > top_p
        p[cut] = 0
        nxt = k.gather(1, torch.multinomial(p, 1))
        for i in range(len(tails)):
            if not done[i]:
                t = int(nxt[i])
                if t in EOT:
                    done[i] = True
                else:
                    got[i].append(t)
        if bool(done.all()):
            break
        x = nxt
        mask = torch.cat([mask, torch.ones(len(tails), 1, dtype=torch.long)], 1)
        pos = mask.sum(1, keepdim=True) - 1
    return [tk.decode(g) for g in got]


ANSWER = "<|im_start|>assistant\n<think>\n\n</think>\n\n"
B = 32


def examples():
    ex = []
    for t in rng.sample([t for t in hand if len(t) == 2], 4):
        ex += [rng.choice(t[0]), rng.choice(t[1])]
    return chat(GUS, ex)


def save(talk, kind):
    with open(out, "a") as f:
        f.write(json.dumps({"k": kind, "t": talk}) + "\n")


said = set()
t0 = time.time()
round_nr = 0
while time.time() < END:
    round_nr += 1
    # 1. what someone might say
    tops = TOPICS[:]
    rng.shuffle(tops)
    lines = []
    ask = [chat(KID, ["Write 14 very different things the player might say about: %s. Mix questions, statements and short reactions, 3 to 14 words each. One per line, no numbers." % t]) + ANSWER for t in tops[:B]]
    for r in write("<|im_start|>", [a[len("<|im_start|>"):] for a in ask], 260, temp=0.9):
        for l in r.split("\n"):
            l = clean(re.sub(r"^[\s\-\d.)]+", "", l), 16)
            if l and l.lower() not in said:
                said.add(l.lower())
                lines.append(l)
    rng.shuffle(lines)
    print("round", round_nr, len(lines), "things to say,", round(time.time() - t0), "s", flush=True)
    # 2. GUS answers
    for i in range(0, len(lines), B):
        if time.time() > END:
            break
        part = lines[i:i + B]
        for q, r in zip(part, write(examples(), ["<|im_start|>user\n%s<|im_end|>\n" % q + ANSWER for q in part], 40)):
            r = clean(r, 28)
            if r:
                save([q, r], "more")
    n = sum(1 for _ in open(out))
    print("   ", n, "talks,", round(time.time() - t0), "s", flush=True)
print("DONE", flush=True)
