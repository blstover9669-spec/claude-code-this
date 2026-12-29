"""Reads GUS's talks (persona.txt): each one a list of turns, and each turn a
list of ways to say it (what someone says first, then GUS, and so on)."""


def read_persona(path):
    out = []
    for block in open(path, encoding="utf-8").read().split("\n\n"):
        turns = []
        for line in block.split("\n"):
            if line[:1] in (">", "="):
                turns.append([w.strip() for w in line[1:].split("|") if w.strip()])
        if len(turns) >= 2:
            assert len(turns) % 2 == 0, block
            out.append(turns)
    return out
