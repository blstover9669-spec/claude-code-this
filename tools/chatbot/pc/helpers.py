"""Things a small AI is bad at, so GUS looks them up: sums, the clock, and which
days he's awake."""
import datetime
import random
import re

SMALL = dict((w, i) for i, w in enumerate("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split()))
TENS = dict((w, (i + 2) * 10) for i, w in enumerate("twenty thirty forty fifty sixty seventy eighty ninety".split()))
OPS = [(r"plus|added to|and|\+", "+"), (r"minus|take away|less|[-\u2212\u2013]", "-"), (r"times|multiplied by|multiply by|x|\*|\u00d7", "*"), (r"divided by|over|/|\u00f7", "/")]
NUM = r"-?\d[\d,]*(?:\.\d+)?|(?:(?:%s)(?:[ -](?:%s))?|%s)(?: hundred(?: and)?(?: (?:%s)(?:[ -](?:%s))?| (?:%s))?)?" % (
    "|".join(TENS), "|".join(list(SMALL)[1:10]), "|".join(sorted(SMALL, key=len, reverse=True)), "|".join(TENS), "|".join(list(SMALL)[1:10]), "|".join(sorted(SMALL, key=len, reverse=True)))
SUM = re.compile(r"^(?:hey |hi )?(?:gus )?(?:can you tell me |do you know |tell me |so |um |uh )?(?:what is|what's|whats|what does|how much is|how much's|calculate)? ?(%s) ?(%s) ?(%s)(?: equals?| make| is| gus| boss)*$" % (
    NUM, "|".join(o for o, _ in OPS), NUM))


def number(t):
    t = t.replace(",", "").replace("-", " ") if not re.match(r"-?\d", t) else t.replace(",", "")
    if re.match(r"-?\d", t):
        return float(t)
    n = 0
    for w in t.split():
        n = n * 100 if w == "hundred" else n + SMALL.get(w, TENS.get(w, 0))
    return float(n)


def sums(text):
    """"What's 7 times 8?" -> an answer, or "" when it isn't a sum."""
    m = SUM.match(re.sub(r"\s+", " ", re.sub(r"[?!=]|[.,](?!\d)", " ", text.lower().replace("\u2019", "'"))).strip())
    if not m:
        return ""
    a, b = number(m.group(1)), number(m.group(3))
    op = [s for o, s in OPS if re.fullmatch(o, m.group(2))][0]
    if op == "/" and b == 0:
        return "You can't divide by zero, boss! Even I know that one."
    r = {"+": a + b, "-": a - b, "*": a * b, "/": a / b if b else 0}[op]
    if abs(r) > 1e12:
        return "That's a number way too big for my cap!"
    s = "{:,}".format(int(r)) if abs(r - round(r)) < 1e-9 else "about {:,.2f}".format(r)
    return random.choice(["That's %s!", "%s! I counted my dots.", "It's %s. My cap is getting warm!", "%s, boss!", "Easy! %s."]) % (s if s[0] != "a" else s) if s[0] != "a" else "That's %s." % s


def my_days(text, days):
    """"When are you online?" -> his real two days, or ""."""
    if re.search(r"\b(?:when|what days?|which days?|how often)\b.{0,24}\b(?:you|gus)\b.{0,12}\b(?:online|awake|on|up|around)\b(?!\s+(?:to|my|the))|\bcan i talk to you\b.*\bwhen\b|\bwhen can i talk to you\b", text, re.I):
        return random.choice(["I'm awake on %s. The other five days I nap!", "On %s, boss! Even mushrooms need their beauty sleep.", "%s are my days! Unless you wake me up on your PC."]) % days
    return ""


def clock(text, now=None):
    """"What time is it?", "What day is it?" -> an answer, or ""."""
    t = re.sub(r"[^a-z' ]", "", text.lower().replace("\u2019", "'")).strip()
    t = re.sub(r"^(hey |hi )?(gus )?(do you know |can you tell me |tell me )?|( gus| boss| right now| now| today| please)+$", "", t).strip()
    now = now or datetime.datetime.now()
    if t in ("what time is it", "what's the time", "what is the time", "what time it is", "the time", "whats the time"):
        return "It's %d:%02d %s, boss!" % ((now.hour - 1) % 12 + 1, now.minute, "in the morning" if now.hour < 12 else "in the afternoon" if now.hour < 18 else "at night" if now.hour >= 21 else "in the evening")
    if t in ("what day is it", "what day it is", "what day is", "which day is it", "what is today", "what's today", "what's the date", "what is the date", "what date is it", "whats the date"):
        return "It's %s, %s %d! %s" % (now.strftime("%A"), now.strftime("%B"), now.day, "One of my days!" if now.weekday() >= 5 else "You got me up early, boss!")
    return ""
