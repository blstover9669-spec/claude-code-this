#!/usr/bin/env python3
"""Tests GUS's PC program (pc/gus.py, pc/way.py) without his brain: the key, his
two days, the door for the game on this PC, the way from afar over real message
servers, and what he says about Cloudflare. test_pc.sh starts those servers. Runs
with any Python, also the Windows one:   test_pc.py [FOLDER_WITH_GUS_PY]"""
import base64, datetime, http.client, json, os, shutil, subprocess, sys, tempfile, threading, time
import numpy as np
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "pc"))
d = tempfile.mkdtemp()
answer = {"code": 404, "got": []}


class Worker(BaseHTTPRequestHandler):
    def do_POST(self):
        b = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        answer["got"].append([self.path, self.headers.get("Authorization"), json.loads(b or b"{}")])
        r = b'{"ok":true}' if answer["code"] == 200 else b'{"ok":false,"error":"x"}'
        self.send_response(answer["code"])
        self.send_header("Content-Length", str(len(r)))
        self.end_headers()
        self.wfile.write(r)

    def log_message(self, *a):
        pass


w = ThreadingHTTPServer(("127.0.0.1", 0), Worker)
threading.Thread(target=w.serve_forever, daemon=True).start()
# (one that works, one whose certificate nobody knows, and one whose first door is shut)
os.environ["GUS_SERVERS"] = "ws://127.0.0.1:19001/mqtt,wss://localhost:19443/mqtt,wss://localhost:19444/mqtt"
os.environ.update(GUS_KEEP=os.path.join(d, "keep"), GUS_PORT="8797", GUS_WORKER="http://127.0.0.1:%d" % w.server_port, NO_PROXY="127.0.0.1", no_proxy="127.0.0.1")
import gus
import way

said, res = [], {}
gus.say = lambda text="", color="": said.append(text)


class Lock:
    __enter__ = __exit__ = lambda *a: None


# two seconds of a tone, getting louder: 16 bit, 25,000 a second
VOICE = (np.sin(np.arange(50000) * 0.1) * np.linspace(500, 20000, 50000)).astype("<i2").tobytes()


class FakeBrain:
    parameters = 7

    def __init__(self):
        self.talk, self.did = [], []

    def forget(self):
        self.talk = []
        self.did.append("forget")

    def recall(self, talk):
        self.talk = list(talk)
        self.did.append("recall")


class FakeHead:
    """Ears, brain and voice that need no files."""
    days = ""

    def __init__(self):
        self.lock = threading.Lock()
        self.brain = FakeBrain()

    def listen(self, pcm):
        return "Hi, how are you?" if len(pcm) > 100 else ""

    thought = 0

    def answer(self, t, name="", owner="", boss=True):
        self.thought += 1
        if t == "crash":
            raise ValueError("boom")
        self.with_them = (name, owner, boss)
        self.brain.talk += [t, "You said " + t]
        return "You said " + t

    def speak(self, t):
        return 25000, VOICE


class Day(datetime.date):
    now = datetime.date(2026, 12, 29)  # a Tuesday

    @classmethod
    def today(cls):
        return cls.now


gus.datetime = type("D", (), {"date": Day, "datetime": datetime.datetime})
g = gus.Gus()
res["waking_up"] = g.awake() == (False, "GUS IS WAKING UP")
g.head = FakeHead()
# --- his two days
res["tuesday_he_sleeps"] = g.awake() == (False, "GUS SLEEPS UNTIL SATURDAY")
Day.now = datetime.date(2027, 1, 2)
res["saturday_awake"] = g.awake() == (True, "")
Day.now = datetime.date(2027, 1, 3)
res["sunday_awake"] = g.awake() == (True, "")
Day.now = datetime.date(2027, 1, 4)
res["monday_not"] = g.awake()[0] is False
g.command("/online")
res["woken_up_for_today"] = g.awake() == (True, "")
Day.now = datetime.date(2027, 1, 5)
res["only_for_today"] = g.awake()[0] is False
g.command("/days friday sunday")
res["other_days"] = g.keep.days() == [4, 6] and gus.Keep().days() == [4, 6] and g.head.days == "Fridays and Sundays"
g.command("/days monday")
g.command("/days monday tuesday friday")
res["always_two"] = g.keep.days() == [4, 6]
g.command("/days sat sun")
res["short_names"] = g.keep.days() == [5, 6]
# --- what speech to text writes, and what was said
HEARD = {
    # his name and "Hi, how are you?"
    "Hey guys!": "Hey Gus!", "He guess": "Hey Gus!", "Hey guess, do you like pizza?": "Hey Gus, do you like pizza?", "Good night, pass.": "Good night, Gus.",
    "Hey, Ghost, how are you?": "Hey, Gus, how are you?", "Hey guess what's up?": "Hey Gus what's up?",
    "Time how are you?": "Hi, how are you?", "Huh, how are you?": "Hi, how are you?", "How and how are you?": "Hi, how are you?", "I'm having you.": "Hi, how are you?", "Huh, how will you?": "Hi, how are you?",
    "How old were you?": "How old are you?", "Hold are you?": "How old are you?", "Hey, that's how are you?": "Hey Gus, how are you?",
    # the game's own words
    "Where can I find a close room?": "Where can I find a glowshroom?", "The glow trunes are yellow.": "The glowshrooms are yellow.", "There's only one glow through in the game.": "There's only one glowshroom in the game.",
    "From Scramble is my game.": "Shroom Scramble is my game.", "I place room scramble with my friends.": "I play Shroom Scramble with my friends.", "Let us play love or rise.": "Let us play Lava Rise.", "Larva Rhys!": "Lava Rise!",
    "Shroom's Crumble is my game.": "Shroom Scramble is my game.", "I took a low shroom.": "I took a glowshroom.", "You can scramble up the wall.": "You can scramble up the wall.", "Inside a glowshroom's cap": "Inside a glowshroom's cap",
    "I'll glue them.": "I'll glue them.", "The lava rises!": "The lava rises!", "When does the lava rise?": "When does the Lava Rise?",
    "Ah.": "", "Hmm": "",
    # and these are right already
    "I love rice.": "I love rice.", "I made scrambled eggs.": "I made scrambled eggs.", "Close the room!": "Close the room!", "The lights glow through the fog.": "The lights glow through the fog.", "My room is big.": "My room is big.",
    "I came from school.": "I came from school.", "Oh": "Oh", "Huh?": "Huh?",
    "Hey, guess what!": "Hey, guess what!", "Okay, guess my favorite color.": "Okay, guess my favorite color.", "Hey, pass me the ball!": "Hey, pass me the ball!", "Okay, toss it.": "Okay, toss it.",
    "How are you?": "How are you?", "I'm with you.": "I'm with you.", "How do you do that?": "How do you do that?", "I have a new game.": "I have a new game.", "Hi, how are you doing?": "Hi, how are you doing?",
    "How old is your snail?": "How old is your snail?", "Time to go!": "Time to go!", "[Music]": "", "Thanks for watching!": "",
}
wrong = {t: gus.heard_right(t) for t, s in HEARD.items() if gus.heard_right(t) != s}
if wrong:
    print("heard wrong:", wrong)
res["hears_right"] = not wrong
# --- the key
g.command("/key")
k = g.keep.get("key")
res["key_made"] = k.startswith("gus-") and len(k) >= 40 and any(k[:8] + "..." in s for s in said) and k.replace("-", "").isalnum()
g.command("/key")
res["same_key_again"] = g.keep.get("key") == k
# (never the whole one in the window, unless you ask for it)
res["key_not_shown"] = not any(k[:14] in s for s in said)
g.command("/key show")
res["key_shown_when_asked"] = any(k in s for s in said) and g.keep.get("key") == k
g.command("/key new")
res["new_key"] = g.keep.get("key") != k and gus.Keep().get("key") == g.keep.get("key")
k = g.keep.get("key")
# --- the door
door = g.open_door()


def ask(path, body=b"", key=None, kind="application/octet-stream", how="POST"):
    c = http.client.HTTPConnection("127.0.0.1", 8797, timeout=10)
    h = {"Content-Type": kind}
    if key:
        h["Authorization"] = "Bearer " + key
    c.request(how, path, body, h)
    r = c.getresponse()
    out = r.status, json.loads(r.read())
    c.close()
    return out


res["no_key_no_answer"] = ask("/hello")[0] == 401 and ask("/talk", b"\1" * 200, "gus-wrong")[0] == 401 and ask("/hello", key="gus-")[0] == 401
res["asleep_says_why"] = ask("/hello", key=k) == (503, {"error": "GUS SLEEPS UNTIL SATURDAY"})
g.command("/online")
res["awake_with_the_key"] = ask("/hello", key=k)[0] == 200 and ask("/hello", key=k, how="GET")[1]["name"] == "GUS"
res["the_game_on_this_pc"] = ask("/hello", key=g.keep.local)[0] == 200
c, a = ask("/talk", b"\1\0" * 200, k)
res["he_answers"] = c == 200 and a["heard"] == "Hi, how are you?" and a["say"] == "You said Hi, how are you?" and a["rate"] == 25000 and len(a["sound"]) > 1000
res["a_noise"] = ask("/talk", b"\1\0", k) == (200, {"heard": "", "say": ""})
res["typed"] = ask("/talk", b'{"text":"Hello!"}', k, "application/json")[1]["say"] == "You said Hello!"
res["too_long"] = ask("/talk", b"\0" * (gus.MOST_SOUND + 9000), k)[0] == 413
res["stays_up"] = ask("/talk", b'{"text":"crash"}', k, "application/json")[0] == 500 and ask("/talk", b"not json", k, "application/json")[0] == 500 and ask("/hello", key=k)[0] == 200
res["nothing_else_there"] = ask("/settings.json", key=k)[0] == 404
again = gus.Gus()
try:
    again.open_door()
    res["not_twice"] = False
except OSError:
    res["not_twice"] = True
# --- the letters: the same as the game's (selftest.gd, _gusway_check)
box = way.Box(bytes([7]) * 32)
o = box.open(b"q", base64.b64decode("GJ+Ks+LyTcuIk1rdDw+Aq3M+FgjkKDbQTVRp1wx+qL5zgPxcMS8Oxa8MEitHNSy9wTwkW8m9d720FoECNKRVIArECa+acrl/j82GirPB8FHSm6mSnUZcWx+gFq5PV9jY"))
res["reads_a_letter_from_the_game"] = box.topic == "shroomscramble/gus/dacadfa9801317caec37250285aa4a24" and o[:4] == (b"HGFEDCBA", 1, 0, 1) and way.unpack(o[4]) == ({"t": "talk", "pred": -5}, b"\1\2\3")
long = os.urandom(30000)
parts = box.close(b"a", b"12345678", {"say": "how are you"}, long)
res["locked"] = len(parts) == 3 and not any(b"how are you" in p or long[100:120] in p for p in parts) and len(set(p[:16] for p in parts)) == 3
bad = bytearray(parts[0]); bad[40] ^= 1
res["only_ours"] = box.open(b"q", parts[0]) is None and box.open(b"a", bytes(bad)) is None and box.open(b"a", b"") is None and way.Box(bytes(32)).open(b"a", parts[0]) is None and box.open(b"a", parts[0]) is not None
sq = way.squeeze(VOICE)
x, y = np.frombuffer(VOICE, "<i2").astype(float), np.frombuffer(way.unsqueeze(sq), "<i2").astype(float)
clean = 10 * np.log10((x ** 2).mean() / ((x - y) ** 2).mean())
res["squeezed_sounds_the_same"] = len(sq) * 4 == len(VOICE) and bool(clean > 20)
# --- online: only when a letter came back, and Cloudflare has the key
threading.Thread(target=g.stay_online, daemon=True).start()


def until(what, seconds=15):
    end = time.time() + seconds
    while time.time() < end:
        if any(what in s for s in said):
            return True
        time.sleep(0.05)
    return False


class Game:
    """The game's end of the way (chat_way.gd), as much as it takes."""

    def __init__(self, key, url, mark=b""):
        w = way.way_of(key)
        self.to, self.mark = way.Box(w).topic, mark
        self.box, self.got_them, self.parts = way.Box(way.person_of(w, mark) if mark else w), [], {}
        self.line = way.Line(url, self, "a")
        self.line.start()

    def got(self, line, packet):
        o = self.box.open(b"a", packet)
        if o is None:
            return
        p = self.parts.setdefault(o[:2], {})
        p[o[2]] = o[4]
        if len(p) == o[3]:
            d, s = way.unpack(b"".join(p[k] for k in range(o[3])))
            del self.parts[o[:2]]
            if d["t"] == "probe":
                line.good = time.time()
            else:
                self.got_them.append((o[0], d, s))

    def ask(self, name, d, sound=b""):
        for p in self.box.close(b"q", name, d, sound):
            self.line.put(self.to + "/q", self.mark + p)

    def hears(self, name, t, seconds=8, n=1):
        """The n-th letter t about this question: (d, sound), or None."""
        end = time.time() + seconds
        while time.time() < end:
            a = [(d, s) for q, d, s in list(self.got_them) if q == name and d["t"] == t]
            if len(a) >= n:
                return a[n - 1]
            time.sleep(0.02)
        return None


res["old_code"] = until("still has the old code")
note = json.load(open(os.path.join(os.environ["GUS_KEEP"], "here.json")))
res["note_for_the_game"] = note["on"] is True and note["port"] == 8797 and note["token"] == g.keep.local and len(note["token"]) >= 32
end = time.time() + 15
while time.time() < end and len(g.way.good()) < 3:
    time.sleep(0.05)
res["all_three_servers"] = len(g.way.good()) == 3 and [l.strict for l in g.way.lines] == [True, False, False]
res["not_online_yet"] = not any("ONLINE" in s for s in said)
answer["code"] = 503
g.kick.set()
res["no_secret_yet"] = until("doesn't have the key yet")
answer["code"] = 401
g.kick.set()
res["another_key"] = until("is a different one")
answer["code"] = 200
g.kick.set()
res["online"] = until("is ONLINE! A test message came back over 3 of 3 servers.")
if gus.WINDOWS:
    # (asked in the thread that keeps the PC awake: it answers with what was set)
    res["pc_stays_awake"] = g.napless is True and until("doesn't go to sleep by itself")
p, key, b = answer["got"][-1]
res["asks_the_worker"] = p == "/bot/check" and key == "Bearer " + k
# --- the game asks from afar, over each of the servers
a, b, c = [Game(k, u) for u in way.SERVERS]
a.ask(b"hello001", {"t": "hello"})
h = a.hears(b"hello001", "hello")
res["he_is_there"] = h is not None and h[0]["on"] is True and h[0]["s"] == g.way.session and until("Your game found him!")
s = h[0]["s"] if h else ""
g.head.thought = 0
q = way.squeeze(np.zeros(16000 * 9, "<i2").tobytes())  # (nine seconds: six parts)
b.ask(b"talk0001", {"t": "talk", "pred": 0, "step": 0, "s": s}, q)
t = b.hears(b"talk0001", "said")
res["he_answers_from_afar"] = len(q) > 5 * way.PART and t is not None and t[0]["heard"] == "Hi, how are you?" and t[0]["say"] == "You said Hi, how are you?" and t[0]["rate"] == 25000 and b.hears(b"talk0001", "got", 1) is not None
loud = list(base64.b64decode(t[0]["loud"])) if t else [0]
res["his_voice_squeezed"] = t is not None and t[1] == way.squeeze(VOICE) and len(loud) == 50 and loud[-1] > loud[0] + 100
c.ask(b"talk0001", {"t": "talk", "pred": 0, "step": 0, "s": s}, q)
t2 = c.hears(b"talk0001", "said")
res["the_same_question_twice"] = t2 is not None and t2[0] == t[0] and g.head.thought == 1
a.ask(b"talk0002", {"t": "talk", "s": "an old one"}, q)
res["from_before_he_restarted"] = (a.hears(b"talk0002", "old") or [{}])[0].get("s") == s and g.head.thought == 1
x = Game("gus-somebody-else", way.SERVERS[0])
x.to = a.to
x.ask(b"talk0003", {"t": "talk", "s": s}, q)
a.line.put(a.box.topic + "/q", b"hello?")
a.ask(b"hello002", {"t": "hello"})
res["nobody_elses_letters"] = a.hears(b"hello002", "hello") is not None and g.head.thought == 1 and not a.hears(b"talk0003", "said", 0.3)
# --- two people at once: a key, a name and a talk of their own each
said.clear()
m1, m2 = bytes.fromhex("a1b2c3d4e5f60718"), b"\0" * 8
f1, f2 = Game(k, way.SERVERS[0], m1), Game(k, way.SERVERS[1], m2)
f1.ask(b"hello011", {"t": "hello", "n": "PICKLES"})
res["a_friend_finds_him"] = f1.hears(b"hello011", "hello") is not None and until("PICKLES found him!")
a.ask(b"talk0011", {"t": "talk", "s": s, "n": "SHRMONK"}, q)
f1.ask(b"talk0011", {"t": "talk", "s": s, "n": "PICKLES"}, q)  # (the same name of the letter: no mix-up)
r1, r2 = a.hears(b"talk0011", "said"), f1.hears(b"talk0011", "said")
res["both_get_an_answer"] = r1 is not None and r2 is not None
res["names_in_the_window"] = until("  SHRMONK: Hi, how are you?") and until("  PICKLES: Hi, how are you?") and not any("  you: " in s for s in said)
f1.ask(b"talk0012", {"t": "talk", "s": s, "n": "PICKLES"}, q)
f1.hears(b"talk0012", "said")
res["knows_who_it_is"] = g.head.with_them == ("Pickles", "Shrmonk", False) and g.keep.get("owner") == "SHRMONK"
g.head.brain.did.clear()
a.ask(b"talk0013", {"t": "talk", "s": s, "n": "SHRMONK"}, q)
a.hears(b"talk0013", "said")
res["everybody_has_their_own_talk"] = g.head.with_them == ("Shrmonk", "Shrmonk", True) and g.head.brain.did == ["recall"] and len(g.talks) == 2 and len(g.talks[m1][1]) == 4
f2.ask(b"talk0014", {"t": "talk", "s": s, "n": "_FUN<b>_"}, q)
f2.hears(b"talk0014", "said")
res["only_letters_in_a_name"] = g.head.with_them[0] == "Funb" and g.with_who == m2
# (nobody reads what somebody else says to him, or speaks for them)
p1 = f1.box.close(b"q", b"talk0015", {"t": "talk", "s": s}, q)[0]
res["nobody_reads_the_others"] = f2.box.open(b"q", p1) is None and a.box.open(b"q", p1) is None and f1.box.topic != f2.box.topic != a.box.topic and base64.b64encode(way.person_of(bytes([7]) * 32, m1)) == b"jUc9bZoAORgU7S4Gok7y/6WwV6dewiY6zBWH803rjfU="
n_thought = g.head.thought
f2.line.put(f2.to + "/q", m2 + p1)
f2.ask(b"hello012", {"t": "hello"})
f2.hears(b"hello012", "hello")
res["nobody_speaks_for_the_others"] = g.head.thought == n_thought
# --- who's who, in what he says
from helpers import call_them, people
res["calls_you_by_your_name"] = call_them("Hey, boss! You're the boss of your PC.", "Pickles", "Shrmonk", False) == "Hey, Pickles! You're the boss of Shrmonk's PC." and call_them("Hi, boss!", "", "", False) == "Hi, friend!" \
    and {call_them("Hi, boss! OK, boss?", "Shrmonk", "Shrmonk", True) for _ in range(60)} == {"Hi, boss! OK, boss?", "Hi, Shrmonk! OK, boss?"} and call_them("Hi, boss!", "", "", True) == "Hi, boss!"
res["knows_your_name"] = all("Pickles" in people(t, "Pickles", "Shrmonk", False) for t in ("What's my name?", "Hey Gus, do you know my name?", "Who am I?", "Do you know who I am?", "Do you know me?")) \
    and all("Shrmonk" in people(t, "Pickles", "Shrmonk", False) for t in ("Who made you?", "Who's your owner?")) and people("Who made you?", "Shrmonk", "Shrmonk", True) == "" \
    and all(people(t, "Pickles", "Shrmonk", False) == "" for t in ("My name is Fin.", "What's your name?", "Who are you?", "Do you know a joke?", "I know my name is cool."))
# --- good night: the servers stay, so the sign can say until when he sleeps
g.command("/offline")
a.ask(b"hello003", {"t": "hello"})
h = a.hears(b"hello003", "hello")
a.ask(b"talk0004", {"t": "talk", "s": s}, q)
res["good_night"] = h is not None and h[0]["on"] is False and h[0]["why"] == "GUS IS SLEEPING" and (a.hears(b"talk0004", "no") or [{}])[0].get("why") == "GUS IS SLEEPING" and ask("/hello", key=k)[1]["error"] == "GUS IS SLEEPING"
# --- a new key: a new place, the old one's gone
g.command("/online")
g.command("/key new")
k2 = g.keep.get("key")
end = time.time() + 15
while time.time() < end and not (g.way.key == k2 and g.way.good()):
    time.sleep(0.05)
n = Game(k2, way.SERVERS[0])
n.ask(b"hello004", {"t": "hello"})
a.ask(b"hello005", {"t": "hello"})
res["a_new_key_a_new_place"] = n.hears(b"hello004", "hello") is not None and a.hears(b"hello005", "hello", 1) is None
# --- a certificate that's known is checked
os.environ["SSL_CERT_FILE"] = os.path.join(tempfile.gettempdir() if len(sys.argv) < 3 else sys.argv[2], "ca.pem")
if os.path.exists(os.environ["SSL_CERT_FILE"]):
    m = Game(k2, way.SERVERS[1])
    m.ask(b"hello006", {"t": "hello"})
    res["a_known_certificate"] = m.hears(b"hello006", "hello") is not None and m.line.strict is True
# --- a server goes away and comes back
if shutil.which("mosquitto"):
    f = os.path.join(d, "m.conf")
    open(f, "w").write("listener 19010 127.0.0.1\nprotocol websockets\nallow_anonymous true\n")
    server = subprocess.Popen(["mosquitto", "-c", f], stderr=subprocess.DEVNULL)
    y = way.Way(k2, g.from_afar, g.awake, g.found, ["ws://127.0.0.1:19010/mqtt"])

    def is_good(want, seconds):
        end = time.time() + seconds
        while time.time() < end and bool(y.good()) != want:
            time.sleep(0.05)
        return bool(y.good()) == want
    r = [is_good(True, 10)]
    server.kill()
    r.append(is_good(False, 5))
    server = subprocess.Popen(["mosquitto", "-c", f], stderr=subprocess.DEVNULL)
    r.append(is_good(True, 15))
    server.kill()
    y.close()
    res["a_server_comes_back"] = r == [True] * 3
# --- no servers at all: he says so, and doesn't say ONLINE
g.way.close()
g.way = way.Way(k2, g.from_afar, g.awake, g.found, ["ws://127.0.0.1:9/mqtt"])
g.way.opened -= 30
said.clear()
g.link = ""
g.kick.set()
res["no_servers"] = until("can't be reached from this PC") and any("127.0.0.1: " in s and "refused" in s.lower() for s in said) and not any("ONLINE" in s for s in said)
g.stop()
note = json.load(open(os.path.join(os.environ["GUS_KEEP"], "here.json")))
res["off"] = note["on"] is False and note["why"] == "THE PC IS OFF"
no = [n for n, v in res.items() if v is not True]
print("squeezed sound: %.0f dB clean" % clean)
print("GUS'S PC PROGRAM on %s: %d checks; false: %d %s" % (sys.platform, len(res), len(no), no), flush=True)
os._exit(len(no))
