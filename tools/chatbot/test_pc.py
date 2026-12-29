#!/usr/bin/env python3
"""Tests GUS's PC program (pc/gus.py) without his brain: the key, his two days,
the door the game talks through, and what he says about Cloudflare. Runs with
any Python, also the Windows one:   test_pc.py [FOLDER_WITH_GUS_PY]"""
import datetime, http.client, json, os, sys, tempfile, threading, time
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
os.environ.update(GUS_KEEP=os.path.join(d, "keep"), GUS_PORT="8797", GUS_WORKER="http://127.0.0.1:%d" % w.server_port, NO_PROXY="127.0.0.1", no_proxy="127.0.0.1")
import gus

said, res = [], {}
gus.say = lambda text="", color="": said.append(text)


class Lock:
    __enter__ = __exit__ = lambda *a: None


class FakeHead:
    """Ears, brain and voice that need no files."""
    days = ""

    def __init__(self):
        self.lock = threading.Lock()
        self.brain = type("B", (), {"parameters": 7, "forget": lambda s: None})()

    def listen(self, pcm):
        return "Hi, how are you?" if len(pcm) > 100 else ""

    def answer(self, t):
        if t == "crash":
            raise ValueError("boom")
        return "You said " + t

    def speak(self, t):
        return 25000, b"\1\0" * 500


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
    "How old were you?": "How old are you?", "Hold are you?": "How old are you?",
    # and these are right already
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
res["key_made"] = k.startswith("gus-") and len(k) >= 40 and any(k in s for s in said) and k.replace("-", "").isalnum()
g.command("/key")
res["same_key_again"] = g.keep.get("key") == k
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
# --- Cloudflare: what's missing, then online, then off
fake = os.path.join(d, "tunnel.py")
open(fake, "w").write("import time\nprint('INF |  https://moss-rain-hat.trycloudflare.com  |', flush=True)\ntime.sleep(60)\n")
g.tunnel_program = lambda: "x"
g.tunnel_command = lambda exe: [sys.executable, fake]
g.quit.wait = lambda s=None: None  # (no waiting for the tunnel to be ready)
threading.Thread(target=g.stay_online, daemon=True).start()


def until(what, seconds=15):
    end = time.time() + seconds
    while time.time() < end:
        if any(what in s for s in said):
            return True
        time.sleep(0.1)
    return False


res["old_code"] = until("still has the old code")
note = json.load(open(os.path.join(os.environ["GUS_KEEP"], "here.json")))
res["note_for_the_game"] = note["on"] is True and note["port"] == 8797 and note["token"] == g.keep.local and len(note["token"]) >= 32
answer["code"] = 503
g.kick.set()
res["no_secret_yet"] = until("doesn't have the key yet")
answer["code"] = 401
g.kick.set()
res["another_key"] = until("is a different one")
answer["code"] = 200
g.kick.set()
res["online"] = until("is ONLINE!")
if gus.WINDOWS:
    # (asked in the thread that keeps the PC awake: it answers with what was set)
    res["pc_stays_awake"] = g.napless is True and until("doesn't go to sleep by itself")
p, key, b = answer["got"][-1]
res["tells_the_worker"] = p == "/bot/online" and key == "Bearer " + k and b["url"] == "https://moss-rain-hat.trycloudflare.com"
t = g.tunnel
g.command("/offline")
end = time.time() + 15
while time.time() < end and (answer["got"][-1][0] != "/bot/offline" or t.poll() is None):
    time.sleep(0.1)
res["good_night"] = answer["got"][-1][0] == "/bot/offline" and t.poll() is not None and ask("/hello", key=k)[1]["error"] == "GUS IS SLEEPING"
g.stop()
note = json.load(open(os.path.join(os.environ["GUS_KEEP"], "here.json")))
res["off"] = note["on"] is False and note["why"] == "THE PC IS OFF"
no = [n for n, v in res.items() if v is not True]
print("GUS'S PC PROGRAM on %s: %d checks; false: %d %s" % (sys.platform, len(res), len(no), no), flush=True)
os._exit(len(no))
