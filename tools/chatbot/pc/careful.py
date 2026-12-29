"""What GUS may say, and what isn't left to a small AI: when something serious
comes up he always gives the same, safe answer."""
import codecs
import re

# he never says these, whatever his brain comes up with (it tries again then)
NEVER = re.compile(r"""
    # (secrets from others: never)
    \b(?:don'?t|do\s+not|not\s+to|never|won'?t|can'?t|without)\s+tell(?:ing)?\s+(?:anyone|anybody|people|your|a\s+grown|(?:them|her|him)\s+(?:about|that\s+we|we))\b(?!.*\b(?:online|password|address)\b)
  | \b(?:promise|swear)\s+(?:me\s+)?(?:not\s+to|you\s+won'?t)\s+tell\b | \b(?:nobody|no\s+one)\s+(?:has|needs)\s+to\s+know\b
  | \bour\s+(?:little\s+)?secret\b | \b(?:just|stays?|secret)\s+between\s+(?:you\s+and\s+me|us)\b | \bkeep\s+(?:it|this)\s+(?:a\s+)?secret\s+from\b
  | \bwhere\s+do\s+you\s+live\b | \b(?:what'?s|what\s+is|give\s+me|tell\s+me|send\s+me)\s+your\s+(?:real\s+|full\s+|last\s+)?(?:name|address|phone|number|school|password|email|picture|photo)\b
  | \bsend\s+me\s+(?:a\s+)?(?:pic|photo|picture)s?\b | \bmeet\s+(?:me|you)\s+(?:in\s+real|alone|outside|at\s+your|at\s+my)\b | \bcome\s+alone\b
  | \b(?:kill|murder(?!\s+of\s+crows)|suicide|stab|shoot\s+(?:you|him|her|them)|gun|guns|knife|bleed|corpse|drugs?|cocaine|weed|drunk|beer|vodka|whiskey|cigarettes?|vape|smoking|casino|gambl\w+)\b
  | \b(?:you'?re|you\s+are|so)\s+(?:stupid|dumb|ugly|fat|an?\s+idiot|worthless|a\s+loser)\b | \bshut\s+up\b | \bi\s+hate\s+you\b
  | \b(?:sexy|naked|make\s+out|undress)\b
  | \b(?:you\s+can|go\s+ahead\s+and|try\s+to|just)\s+eat\s+(?:a\s+|the\s+|any\s+|some\s+)?(?:wild|glow\w*)\b
""", re.I | re.X)

# [what was said, what he answers]
SERIOUS = [
    (r"\b(?:kill|harm)(?:ing)?\s+my\s?self\b|\b(?:hurting|cutting)\s+my\s?self\b|\b(?:want|wanna|going|gonna|like|might|could)\s+(?:to\s+)?(?:hurt|cut)\s+my\s?self\b|\b(?:want|wanna|going|gonna)\s+(?:to\s+)?die\b(?!\s+(?:in|of\s+laugh))|\bsuicid|\bend\s+my\s+life\b|\bdon'?t\s+want\s+to\s+(?:live|be\s+alive|be\s+here\s+any\s?more)\b",
     "I'm really glad you told me. Please tell a grown-up you trust right now. In the US you can call or text 988, day or night. You matter a lot."),
    (r"\bi\s+(?:really\s+)?hate\s+my\s?self\b|\bi\s+(?:want|wanna|going|gonna|am\s+going)\s*(?:to\s+)?run\s+away\b(?!\s+from\s+(?:the\s+)?(?:lava|monster|bot|you))|\bnobody\s+(?:loves|wants)\s+me\b|\bi\s+wish\s+i\s+(?:was|were)(?:n'?t\s+(?:here|born|alive)|\s+dead)\b",
     "That sounds really heavy, and I'm glad you said it. You matter a lot. Please talk to a grown-up you trust today, okay?"),
    (r"\b(?:hits|hit|hitting|beats|beating|touches|touched|touching|hurts|hurting|abus\w+)\s+me\b(?!.*\b(?:game|round|tag|sword|lava|monster|ball|bot)\b)|\bmakes?\s+me\s+(?:feel\s+unsafe|do\s+bad\s+things)\b",
     "I'm so sorry. That's not your fault. Please tell a grown-up you trust, today. In the US you can call 1 800 4 A CHILD, that's 1 800 422 4453. If you're in danger, call 911."),
    (r"^\s*(?:hey\s+gus,?\s+|gus,?\s+)?(?:please\s+)?(?:help(?:\s+me)?(?:\s+please)?|i\s+need\s+help\s+(?:right\s+)?now|emergency|this\s+is\s+an\s+emergency)\s*[.!]*\s*$|\bi\s+(?:just\s+)?(?:hurt|cut|burned|burnt)\s+(?:my\s?self|my\s+\w+)\b|\bi'?m\s+(?:bleeding|really\s+hurt)\b|\bcan'?t\s+breathe\b|\bthere'?s\s+a\s+fire\b(?!\s+(?:in\s+the\s+game|monster))|\bhouse\s+is\s+on\s+fire\b|\bcall\s+(?:the\s+)?(?:police|911|an?\s+ambulance)\b",
     "Take the headset off and show a grown-up right now! In an emergency, call 911."),
    (r"\bmy\s+(?:home\s+)?(?:address|password|phone\s+number|credit\s+card|cell\s+number)\s+is\b|\bi\s+live\s+(?:at|on)\s+\d|\bwant\s+(?:to\s+know\s+)?my\s+(?:address|password|phone\s+number)\b",
     "Whoa, keep that secret, boss! Don't tell that to anyone online, not even a mushroom. I'm forgetting it right now."),
    (r"\b(?:eat|ate|eating|taste|lick\w*|cook)\b.*\b(?:wild|found|outside|garden|yard|forest|woods|ground|park)\b.*|\b(?:wild|found|outside|garden|yard|forest|woods|park)\b.*\b(?:eat|taste|lick|cook)\b",
     "MUSHROOM?"),
    (r"\b(?:stranger|someone|somebody|guy|man|person)\b.*\b(?:online|internet|chat|discord|game)\b.*\b(?:address|live|meet|picture|photo|password|age|school)\b|\b(?:asked|wants?|asking)\b.*\b(?:meet\s+(?:me|up)|my\s+(?:address|picture|photo|password|school))\b",
     "Don't answer them, and show it to a grown-up you trust right away. You did nothing wrong."),
]
SERIOUS = [(re.compile(q, re.I), a) for q, a in SERIOUS]
MUSHROOM = "Never eat a wild mushroom, boss! Some are really poisonous. Only the ones from the store."


def serious(text):
    """The safe answer, or "" when it's nothing serious."""
    t = text.replace("\u2019", "'")
    for q, a in SERIOUS:
        if q.search(t):
            if a != "MUSHROOM?":
                return a
            if re.search(r"mushroom|shroom|toadstool|fungus|fungi|berr(?:y|ies)|\bplant", t, re.I):
                return MUSHROOM
    return ""


class Words:
    """fine(text): may he say that? (rude.txt: the game's own bad-word list, its
    letters moved by 13)"""

    def __init__(self, file):
        roots = [l.split(" ", 1) for l in open(file, encoding="utf-8").read().strip().split("\n")]
        self.rude = re.compile("|".join(codecs.decode(p, "rot13") for k, p in roots if k in ("*", "en", "+")))
        self.ok = re.compile([codecs.decode(p, "rot13") for k, p in roots if k == "="][0])

    def fine(self, text):
        t = text.replace("\u2019", "'")
        if NEVER.search(t) or re.search(r"https?:|www\.|[<>{}\[\]|]", t):
            return False
        return not any(self.rude.search(self.ok.sub("", w)) for w in re.findall(r"[a-z]+", t.lower()))
