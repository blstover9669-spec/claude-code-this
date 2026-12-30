"""GUS on your PC: his ears (speech to text), his brain (brain.py), his voice (text
to speech), and the door the game talks to him through. GUS.cmd starts this.

    /key       makes your API key (for Cloudflare)
    /online    he's awake today, whatever day it is
    /offline   he goes to sleep
    /days      the two days a week he's awake
    anything else you type, you say to him

The game reaches him in two ways: the copy on this PC straight away, and the
Quest over the servers of the online rooms (way.py), locked with the key."""
import base64
import datetime
import hmac
import json
import os
import queue
import re
import secrets
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
# (half the processor at most, and the game on the same PC goes first)
HALF = max(1, min(6, (os.cpu_count() or 2) // 2))
os.environ.setdefault("OPENBLAS_NUM_THREADS", str(HALF))
if os.name == "nt":
    import ctypes
    ctypes.windll.kernel32.SetPriorityClass(ctypes.c_void_p(-1), 0x4000)
    # (numpy's math doesn't know the newest chips and would take the slow way:
    # every chip with AVX2, nearly all since 2013, can do it like this)
    if "OPENBLAS_CORETYPE" not in os.environ and ctypes.windll.kernel32.IsProcessorFeaturePresent(40):
        os.environ["OPENBLAS_CORETYPE"] = "Haswell"
import numpy as np  # noqa: E402
from careful import Words, serious  # noqa: E402
from helpers import call_them, clock, my_days, people, sums  # noqa: E402
from way import Way, squeeze, tls, unsqueeze  # noqa: E402

VERSION = "1.4"
NAME = "GUS"
WORKER = os.environ.get("GUS_WORKER", "https://shroombans.blstover9669.workers.dev")
WINDOWS = os.name == "nt"
KEEP = os.environ.get("GUS_KEEP") or (os.path.join(os.environ["APPDATA"], "ShroomScrambleGUS") if WINDOWS else os.path.expanduser("~/.local/share/ShroomScrambleGUS"))
PORT = int(os.environ.get("GUS_PORT", "8767"))
DAY = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
MOST_SOUND = 16000 * 2 * 20  # 20 seconds
PITCH = 1.16  # a small mushroom has a high voice
SPEED = 0.9

PINK, GREEN, YELLOW, RED, GRAY, BOLD, END = ("\033[95m", "\033[92m", "\033[93m", "\033[91m", "\033[90m", "\033[1m", "\033[0m")
ART = r"""
        .-'''''-.
      .'  o   O  '.
     /  O    o   o \      %s%sG U S  %s%s
     '-.._______..-'      your own AI, 149 million numbers big
          | . . |
          |  u  |
          '-----'
"""


# (a click into a Windows window stops everything that writes into it: only this
# one line-writer waits then, and GUS goes on)
to_write = queue.Queue()


def say(text="", color=""):
    to_write.put("\r" + color + text + (END if color else "") + "\n")


def _writer():
    while True:
        t = to_write.get()
        try:
            sys.stdout.write(t)
            sys.stdout.flush()
        except (OSError, ValueError):
            pass
        to_write.task_done()


def all_written(most=2.0):
    end = time.time() + most
    while to_write.unfinished_tasks and time.time() < end:
        time.sleep(0.02)


threading.Thread(target=_writer, daemon=True).start()


# ---------------------------------------------------------------- what's kept

class Keep:
    """settings.json: the key and the days. here.json: how the game on this PC
    finds him (a new word to get in, every time he starts)."""

    def __init__(self):
        os.makedirs(KEEP, exist_ok=True)
        self.file = os.path.join(KEEP, "settings.json")
        try:
            self.d = json.load(open(self.file, encoding="utf-8"))
        except (OSError, ValueError):
            self.d = {}
        self.local = secrets.token_hex(24)

    def get(self, k, other=None):
        return self.d.get(k, other)

    def set(self, k, v):
        self.d[k] = v
        with open(self.file + ".new", "w", encoding="utf-8") as f:
            json.dump(self.d, f)
        os.replace(self.file + ".new", self.file)

    def here(self, on, why=""):
        f = os.path.join(KEEP, "here.json")
        try:
            with open(f + ".new", "w", encoding="utf-8") as h:
                json.dump({"v": 1, "on": on, "port": PORT, "token": self.local, "why": why}, h)
            os.replace(f + ".new", f)
        except OSError:
            pass

    def days(self):
        d = self.d.get("days")
        return d if isinstance(d, list) and len(d) == 2 else [5, 6]


# ------------------------------------------------------ ears, brain and voice

# "Hey Gus" and what it's written down as instead (tried out with 7 voices)
HELLO = r"hey|hi|hello|yo|bye|goodbye|good ?night|good morning|good evening|good afternoon|thanks|thank you|sorry|okay|ok|wake up|night|morning|come on"
SOUNDS_LIKE_HIM = r"guys|ghost|puss|goes|kuss|gosh|gas|gaz|goose|gust|thus|dust|dus|gus|cuss|bus|guus|guss|gussy|us|gauss|goss|guests?|kas|kass|cass|cas|kosh|gras|grass|russ|duff|girls|(?:guess|toss|pass)(?!,? (?:what(?!\')|who(?!\')|whose|my|me|the|how|where|when|which|why|it|that|this|these|your|a|an|again|if|his|her|their|and)\b)"
NAMED = re.compile(r"^((?:%s)[,.!]? )(?:%s)\b" % (HELLO, SOUNDS_LIKE_HIM), re.I)
ONLY_HIM = re.compile(r"^(?:he (?:guess|goes|gus)|agos|hate us|hate gus|take us|hey ?gas|eggas|hey, ?gus|a gus|hey,? (?:%s))[.!?]*$" % SOUNDS_LIKE_HIM, re.I)
HI = r"i|i'm|aye|eye|high|hi|hey|hay|ha|hah|huh|hut|hot|han|hun|ham|hum|ah|a|time|kai|tie|how|how and|and"
HOW_ARE_YOU = re.compile(r"^(?:(?:%s)[,.!]? how(?: are| is| were| will|'re|)? you|i(?:'m|'ll| am)? (?:halfway|half way|having|have a|have for|have with|have|hover),? you)[.!?]*$" % HI, re.I)
HOW_OLD = re.compile(r"^(?:how old (?:were|will|is|all)|hold are) you\b", re.I)


# the game's own words: speech to text doesn't know them, and writes what sounds
# like them ("close room", "from scramble", "love or rise"; tried out with 6 voices)
GLOW = r"(?:glow|glue|blow|glo|gloa|gloss|glaw|glove|grow|closed?|glosh|gloash|gloach)[ -]?(?:sh?|t|b|d|f|ch)?r(?:oo|u|ew)[mn]e?"
NOT_SHROOM = r"(?!(?:can|then|them|him|been|run|came|come|some|same|than|ten|fun|sun|son|done|game|time|name)\b)"
SHROOM = NOT_SHROOM + r"(?:s|sh|shr|shur|c|ch|chr|t|tr|d|dr|th|thr|str|cr|f|fr|b|br|g|gr|sw|r)[aeiou]{1,2}r?(?:m|n|mp|b)[eb]?'?s?|shroom'?s?|through"
GAME_WORDS = [(re.compile(a, re.I), b) for a, b in (
    (r"\b(?!glowshroom's)(?:%s|(?:b|be|g)?l(?:ow|oo|aw)[ -]?shroom)'?s\b" % GLOW, "glowshrooms"),
    (r"\b(?:%s|(?:b|be|g)?l(?:ow|oo|aw)[ -]?shroom|grocery room|gloshem|glossem)\b(?!'s)|\bglow through\b(?! (?:the|my|your|a|an|it|that|this|all)\b)" % GLOW, "glowshroom"),
    (r"\b(?:%s),?[ -](?:scrambled?|scrabbled?|scrammell?)\b(?! eggs?\b)" % SHROOM, "Shroom Scramble"),
    (r"\bshroom'?s?[ -]?(?:s?cramble|scrample|crumble|ramble)\b", "Shroom Scramble"),
    (r"\b(?:lava|larva|larver|laver|lauver|lover)[ -]?(?:or |a )?(?:rise|rice|arise|rhys|rides)\b|\blove (?:or (?:rise|rice|eyes)|a?rise|a rice(?![ -]\w))\b", "Lava Rise"),
    (r"\bplace (?=Shroom Scramble)", "play "),
    (r"\b(?:shrums?|trooms|shroom's|shurims|shrumes|shrunes)\b", "Shrooms"),
)]


def heard_right(t):
    """What speech to text gets wrong about talking to him: "Hey guys" is "Hey
    Gus". And it writes [Music] or (laughs) for noises: that's nobody talking."""
    t = re.sub(r"\[[^\]]*\]|\([^)]*\)|\u266a[^\u266a]*\u266a?|\*[^*]*\*", "", t).strip()
    if not re.search(r"[A-Za-z0-9]", t):
        return ""
    if HOW_ARE_YOU.match(t):
        return "Hi, how are you?"
    if ONLY_HIM.match(t):
        return "Hey Gus!"
    t = HOW_OLD.sub("How old are you", t)
    t = re.sub(r"^(hey|hi|hello)[,.!]? (?:that's|it's|this|does|just),? (?=how are you\b)", r"\1 Gus, ", t, flags=re.I)
    t = NAMED.sub(lambda m: m.group(1) + "Gus", t)
    t = re.sub(r"\b(\w+)(?:,? \1\b){3,}", r"\1", t, flags=re.I)  # (it got stuck on a word)
    for a, b in GAME_WORDS:
        t = a.sub(b, t)
    # (what it makes up when it's quiet, and sounds that aren't words)
    if t.lower().strip(" .,!") in ("ah", "um", "umm", "hm", "hmm", "mm", "mmm", "er", "erm", "you", "thank you for watching", "thanks for watching", "bye-bye", "the end", "uh", "thank you very much for watching", "i'll see you next time"):
        return ""
    return t[0].upper() + t[1:]


class Head:
    def __init__(self, tell=lambda t: None):
        import sherpa_onnx
        from brain import Brain
        n = min(4, HALF)
        tell("his ears")
        e = os.path.join(HERE, "ears", "base.en-")
        self.ears = sherpa_onnx.OfflineRecognizer.from_whisper(encoder=e + "encoder.int8.onnx", decoder=e + "decoder.int8.onnx", tokens=e + "tokens.txt", num_threads=n)
        tell("his voice")
        v = os.path.join(HERE, "voice")
        model = [f for f in os.listdir(v) if f.endswith(".onnx")][0]
        self.voice = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(
            vits=sherpa_onnx.OfflineTtsVitsModelConfig(model=os.path.join(v, model), tokens=os.path.join(v, "tokens.txt"), data_dir=os.path.join(v, "espeak-ng-data")), num_threads=n)))
        tell("his brain")
        self.brain = Brain(os.path.join(HERE, "brain", "gus.brain"), os.path.join(HERE, "brain", "tokenizer.json"))
        self.days = "Saturdays and Sundays"
        self.words = Words(os.path.join(HERE, "brain", "rude.txt"))
        self.lock = threading.Lock()

    def listen(self, pcm):
        """16 bit sound, 16,000 a second -> what was said."""
        x = np.frombuffer(pcm[:len(pcm) // 2 * 2], "<i2").astype(np.float32) / 32768
        if len(x) < 3200 or float(np.abs(x).max()) < 0.004:
            return ""
        x = x / max(0.05, float(np.abs(x).max())) * 0.6
        s = self.ears.create_stream()
        s.accept_waveform(16000, np.concatenate([np.zeros(3200, np.float32), x, np.zeros(8000, np.float32)]))
        self.ears.decode_stream(s)
        return heard_right(s.result.text.strip())

    def speak(self, text):
        """-> (how many a second, 16 bit sound)"""
        a = self.voice.generate(text, sid=0, speed=SPEED)
        x = np.asarray(a.samples, dtype=np.float32)
        if len(x) == 0:
            return 22050, b""
        x = x / max(0.05, float(np.abs(x).max())) * 0.85
        return int(a.sample_rate * PITCH), (x * 32767).astype("<i2").tobytes()

    def answer(self, text, name="", owner="", boss=True):
        """name: who he's talking to; owner: whose he is; boss: is that the owner?"""
        return call_them(self.think(text, name, owner, boss), name, owner, boss)

    def think(self, text, name, owner, boss):
        # (serious things aren't left to a small AI, and sums aren't its thing)
        t = serious(text) or sums(text) or clock(text) or my_days(text, self.days) or people(text, name, owner, boss)
        if t:
            self.brain.talk += [text, t]
            self.brain.read(self.brain.ids("<|im_start|>user\n%s<|im_end|>\n<|im_start|>assistant\n%s<|im_end|>\n" % (text, t)))
            return t
        return self.brain.answer(text[:300], fine=self.words.fine)


# ------------------------------------------------------------- the whole thing

class Gus:
    def __init__(self):
        self.keep = Keep()
        self.head = None
        self.napless = False
        self.forced = None  # a day he was woken up (or sent to sleep) by hand
        self.link = "starting"
        self.way = None
        self.asked = {}  # who asked for him from afar, and when last
        self.with_who = b""  # who he's talking to now (their mark; b"" is the owner)
        self.talks = {}  # and what he said with whom, and when
        self.quit = threading.Event()
        self.kick = threading.Event()

    # --- his two days

    def awake(self):
        """Is he awake today, and if not, why (for the sign in the game)?"""
        today = datetime.date.today()
        if self.head is None:
            return False, NAME + " IS WAKING UP"
        if self.forced and self.forced[0] == today:
            return (True, "") if self.forced[1] else (False, NAME + " IS SLEEPING")
        if today.weekday() in self.keep.days():
            return True, ""
        for i in range(1, 8):
            d = (today.weekday() + i) % 7
            if d in self.keep.days():
                return False, "%s SLEEPS UNTIL %s" % (NAME, DAY[d].upper())
        return False, NAME + " IS SLEEPING"

    def days_text(self):
        return " and ".join(DAY[d] for d in sorted(self.keep.days()))

    # --- what the game asks for

    def turn_to(self, who):
        """His mind is on one person at a time, and he remembers the others. After
        three minutes it's a new talk."""
        now, b = time.time(), self.head.brain
        when, talk = self.talks.get(who, (0.0, []))
        if now - when > 180:
            b.forget()
        elif who != self.with_who:
            b.recall(talk)
        self.with_who = who

    def called(self, name):
        """A name out of the game: only letters and numbers, and no bad words."""
        name = re.sub(r"[^\w '-]", "", str(name or "")).replace("_", " ").strip()[:20]
        w = getattr(self.head, "words", None)
        return name if name and (w is None or w.fine(name)) else ""

    def talk(self, pcm=None, text=None, name="", who=b""):
        """who: their mark (b"" is the owner)"""
        with self.head.lock:
            now = time.time()
            heard = text if text is not None else self.head.listen(pcm)
            if not heard:
                return {"heard": "", "say": ""}
            name = self.called(name)
            if who == b"" and name and name != self.keep.get("owner"):
                self.keep.set("owner", name)  # (so the others can ask him whose he is)
            self.turn_to(who)
            t = self.head.answer(heard, name.title(), self.keep.get("owner", "").title(), who == b"")
            rate, sound = self.head.speak(t)
            self.talks[who] = (time.time(), list(self.head.brain.talk[-6:]))
            if len(self.talks) > 40:
                del self.talks[min(self.talks, key=lambda k: self.talks[k][0])]
        say("  %s: %s" % (name or "you", heard), GRAY)
        say("  %s: %s" % (NAME, t), PINK)
        return {"heard": heard, "say": t, "rate": rate, "sound": sound, "took": round(time.time() - now, 2)}

    def from_afar(self, d, sound, who):
        """What a game asked over the servers -> his answer, the sound squeezed."""
        up, why = self.awake()
        if not up:
            return {"t": "no", "why": why}, b""
        a = self.talk(pcm=unsqueeze(sound[:MOST_SOUND // 4], d.get("pred", 0), d.get("step", 0)), name=d.get("n", ""), who=who)
        s = a.pop("sound", b"")
        # (how loud he is, every 40 ms: for his mouth)
        x, n = np.frombuffer(s, "<i2").astype(np.float32) / 32768, int(a.get("rate", 22050) * 0.04)
        loud = [min(255, int(float(np.sqrt(np.mean(x[i:i + n] ** 2))) * 4 * 255)) for i in range(0, len(x), n)]
        return {"t": "said", **a, "loud": base64.b64encode(bytes(loud)).decode()}, squeeze(s)

    def found(self, d, who):
        """A game asked for him."""
        now = time.time()
        if now - self.asked.get(who, 0.0) > 600:
            say("  %s found him!" % ("Your game" if who == b"" else self.called(d.get("n", "")) or "Somebody"), GREEN)
        self.asked[who] = now

    def allowed(self, header):
        w = (header or "").removeprefix("Bearer ").strip().encode()
        return any(k and hmac.compare_digest(w, k.encode()) for k in (self.keep.get("key", ""), self.keep.local))

    # --- Cloudflare: does it have the same key? (the game gets it from there)

    def worker(self, path, data, seconds=20):
        """-> (code, answer): 0 when it can't be reached."""
        r = urllib.request.Request(WORKER + path, json.dumps(data).encode(), {"Content-Type": "application/json", "Authorization": "Bearer " + self.keep.get("key", ""), "User-Agent": "GUS/" + VERSION})
        try:
            with urllib.request.urlopen(r, timeout=seconds, context=tls() if WORKER.startswith("https") else None) as a:
                return a.status, json.loads(a.read() or b"{}")
        except urllib.error.HTTPError as e:
            try:
                return e.code, json.loads(e.read() or b"{}")
            except ValueError:
                return e.code, {}
        except (OSError, ValueError) as e:
            return 0, {"error": str(e)}

    def status(self, now, text, color):
        if now != self.link:
            self.link = now
            say(text, color)

    def no_nap(self, up):
        """While he's awake, Windows doesn't fall asleep by itself (the screen may
        go off). Not on battery. Always from the same thread: it counts for that."""
        if not WINDOWS:
            return
        import ctypes
        power = (ctypes.c_ubyte * 12)()
        ctypes.windll.kernel32.GetSystemPowerStatus(ctypes.byref(power))
        on = bool(up and power[0] != 0)
        if on != self.napless:
            self.napless = on
            ctypes.windll.kernel32.SetThreadExecutionState(ctypes.c_uint(0x80000001 if on else 0x80000000))
            if on:
                say("  (While he's awake, this PC doesn't go to sleep by itself. The screen may go off.)", GRAY)

    def stay_online(self):
        """In the background: with a key, he's there for the game on the servers of
        the online rooms. ONLINE is only said when a letter really came back over
        one, and Cloudflare has the same key."""
        checked = 0.0
        while not self.quit.is_set():
            up, why = self.awake()
            self.keep.here(up, why)
            self.no_nap(up)
            key, wait = self.keep.get("key"), 15
            if key and (self.way is None or self.way.key != key):
                if self.way:
                    self.way.close()
                self.way = Way(key, self.from_afar, self.awake, self.found)
                checked = 0.0
            if not up:
                # (the servers stay: the sign in the game says until when he sleeps)
                self.link = "asleep"
            elif not key:
                self.status("nokey", "\n  %s is awake, and the game on THIS PC can talk to him.\n  For your Quest he needs a key: type /key" % NAME, YELLOW)
            else:
                good, wait = self.way.good(), 2
                if not good:
                    if time.time() - self.way.opened > 20:
                        self.status("noway", "\n  The servers of your online rooms can't be reached from this PC:\n%s\n  Trying again..." % "\n".join("     %s: %s" % (l.host, l.why[:70]) for l in self.way.lines), RED)
                elif self.link != "online" or time.time() - checked > 600:
                    wait = 10
                    code, a = self.worker("/bot/check", {})
                    if code == 200:
                        checked, wait = time.time(), 15
                        self.status("online", "\n  %s is ONLINE! A test message came back over %d of %d servers.\n  Go to the Testing place and talk to him." % (NAME, len(good), len(self.way.lines)), GREEN + BOLD)
                    elif code == 404:
                        self.status("oldworker", "\n  Cloudflare still has the old code. Paste the new worker-code.txt in your Worker.\n  (I look again every 10 seconds.)", YELLOW)
                    elif code == 503:
                        self.status("nosecret", "\n  Cloudflare doesn't have the key yet. Add it there as a Secret named CHATBOT_KEY.\n  (I look again every 10 seconds.)", YELLOW)
                    elif code in (401, 403):
                        self.status("badkey", "\n  The key in Cloudflare is a different one. Type /key and put that one in CHATBOT_KEY.\n  (I look again every 10 seconds.)", YELLOW)
                    else:
                        self.status("noworker", "\n  Your Worker doesn't answer (%s). Trying again..." % (code or a.get("error", "no internet")), RED)
                else:
                    wait = 15
            self.kick.wait(wait)
            self.kick.clear()

    # --- the door

    def open_door(self):
        g = self

        class Door(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"
            server_version = "GUS"
            sys_version = ""

            def log_message(self, *a):
                pass

            def back(self, code, d):
                b = json.dumps(d).encode()
                self.send_response(code)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(b)))
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                self.wfile.write(b)

            def body(self):
                n = int(self.headers.get("Content-Length") or 0)
                if n > MOST_SOUND + 4096:
                    # (heard to the end, or the other side doesn't hear the no)
                    n = min(n, 4000000)
                    while n > 0:
                        b = self.rfile.read(min(n, 65536))
                        if not b:
                            break
                        n -= len(b)
                    self.close_connection = True
                    return None
                return self.rfile.read(n)

            def do_GET(self):
                self.do_POST()

            def do_POST(self):
                try:
                    b = self.body()
                    if b is None:
                        return self.back(413, {"error": "THAT WAS TOO LONG"})
                    if not g.allowed(self.headers.get("Authorization")):
                        return self.back(401, {"error": "WRONG KEY"})
                    up, why = g.awake()
                    if not up:
                        return self.back(503, {"error": why})
                    if self.path == "/hello":
                        return self.back(200, {"name": NAME, "awake": True, "parameters": g.head.brain.parameters})
                    if self.path == "/talk":
                        name = self.headers.get("X-Name") or ""
                        a = g.talk(text=str(json.loads(b or b"{}").get("text", ""))[:300].strip(), name=name) if "json" in (self.headers.get("Content-Type") or "") else g.talk(pcm=b, name=name)
                        if "sound" in a:
                            a["sound"] = base64.b64encode(a["sound"]).decode()
                        return self.back(200, a)
                    self.back(404, {"error": "NOTHING HERE"})
                except (ConnectionError, TimeoutError):
                    pass
                except Exception as e:  # (he stays up, whatever it was)
                    say("  Oops: %s" % e, RED)
                    try:
                        self.back(500, {"error": "GUS GOT CONFUSED"})
                    except OSError:
                        pass

        ThreadingHTTPServer.allow_reuse_address = not WINDOWS
        s = ThreadingHTTPServer(("127.0.0.1", PORT), Door)
        s.daemon_threads = True
        threading.Thread(target=s.serve_forever, daemon=True).start()
        return s

    # --- the window

    def make_key(self, new=False, show=False):
        key = self.keep.get("key", "")
        fresh = new or not key
        if fresh:
            key = "gus-" + secrets.token_urlsafe(30).replace("_", "a").replace("-", "b")
            self.keep.set("key", key)
            self.link = "new key"
        copied = False
        if WINDOWS:
            try:
                copied = subprocess.run("clip", input=key.encode("ascii"), shell=True, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
            except (OSError, subprocess.SubprocessError):
                pass
        # (never the whole key by itself: it would be in every picture and log)
        say("\n  Your API key%s: %s" % ("" if fresh else " (the same one as before)", key if show else key[:8] + "..."), GREEN + BOLD)
        if not show:
            say("  It's copied already, just paste it. (I only show how it starts, so nobody can read it in a picture.)" if copied else "  Type /key show to see all of it.")
        say("\n  Put it in Cloudflare, nowhere else: your Worker > Settings > Variables and Secrets")
        say("     CHATBOT_KEY is there already? Edit it.  It isn't? Add it: Type Secret, Name CHATBOT_KEY")
        say("     Value: paste it     then Deploy")
        say("  Never show it to anyone, not in a video and not in a chat." + ("" if fresh else "  (/key new makes a new one.)"), YELLOW)
        self.kick.set()

    def set_days(self, words):
        d = []
        for w in re.findall(r"[a-z]+", words.lower()):
            h = [i for i, n in enumerate(DAY) if n.lower().startswith(w[:3]) and len(w) >= 3]
            d += [i for i in h if i not in d]
        if len(d) != 2:
            say("  He's awake on %s. Two other days: /days friday saturday" % self.days_text())
            return
        self.keep.set("days", sorted(d))
        self.head.days = self.days_text().replace(" ", "s ", 1) + "s"
        self.forced = None
        say("  OK! Now he's awake on %s." % self.days_text(), GREEN)
        self.show_awake()

    def show_awake(self):
        up, why = self.awake()
        if not up:
            say("\n  It's %s, and his days are %s. So he's asleep now.\n  Type /online to wake him up for today." % (DAY[datetime.date.today().weekday()], self.days_text()), YELLOW)
        self.kick.set()

    def command(self, line):
        """One line typed in the window. False: close."""
        w = line.strip()
        c = w.lower().split(" ")[0] if w else ""
        if not w:
            return True
        if c in ("/quit", "/exit", "/close", "quit", "exit"):
            return False
        if c == "/key":
            self.make_key("new" in w.lower().split(" ")[1:], "show" in w.lower().split(" ")[1:])
        elif c == "/online":
            self.forced = (datetime.date.today(), True)
            say("  %s is awake!" % NAME, GREEN)
            self.keep.here(*self.awake())  # (the game on this PC knows it at once)
            self.link = ""
            self.kick.set()
        elif c == "/offline":
            self.forced = (datetime.date.today(), False)
            say("  Good night, %s! (/online wakes him up again)" % NAME, YELLOW)
            self.keep.here(*self.awake())
            self.kick.set()
        elif c == "/days":
            self.set_days(w[5:])
        elif c.startswith("/"):
            say("  /key  your API key     /online  wake him up     /offline  sleep     /days  his two days     /quit  close")
        else:
            with self.head.lock:
                self.turn_to(b"")
                me = self.keep.get("owner", "").title()
                t = self.head.answer(w, me, me)
                self.talks[b""] = (time.time(), list(self.head.brain.talk[-6:]))
            say("  %s: %s" % (NAME, t), PINK)
        return True

    def run(self):
        if WINDOWS:
            os.system("")  # (colors in the window)
        say(ART % (BOLD, PINK, VERSION, END))
        try:
            door = self.open_door()
        except OSError:
            say("  %s is already running in another window. Close that one first." % NAME, RED)
            all_written()
            return 1
        self.keep.here(False, NAME + " IS WAKING UP")
        try:
            self.head = Head(lambda t: say("  waking up %s..." % t, GRAY))
        except Exception as e:
            say("\n  He doesn't wake up: %s\n  Is everything unzipped? The folder \"files\" has to be next to GUS.cmd." % e, RED)
            all_written()
            return 1
        self.head.days = self.days_text().replace(" ", "s ", 1) + "s"
        say("\n  Awake! Type something to talk to him, or /help.  (Keep this window open: when it's closed, he's off.)", GREEN)
        self.show_awake()
        threading.Thread(target=self.stay_online, daemon=True).start()
        if WINDOWS:
            self.when_closed()
        try:
            while True:
                try:
                    line = input()
                except EOFError:
                    self.quit.wait()
                    break
                if not self.command(line):
                    break
        except KeyboardInterrupt:
            pass
        self.stop()
        door.shutdown()
        return 0

    def stop(self):
        self.quit.set()
        self.kick.set()
        self.keep.here(False, "THE PC IS OFF")
        if self.way:
            self.way.close()
        all_written(1.0)

    def when_closed(self):
        """The window's X: off everywhere, too."""
        import ctypes
        kind = ctypes.WINFUNCTYPE(ctypes.c_int, ctypes.c_uint)

        def closing(_):
            self.stop()
            return 0
        self._closing = kind(closing)
        ctypes.windll.kernel32.SetConsoleCtrlHandler(self._closing, 1)


def try_out():
    """For testing the files: he says something, hears himself, and answers."""
    h = Head(lambda t: print("loading", t, flush=True))
    out = {"parameters": h.brain.parameters}
    rate, sound = h.speak("Hi, how are you?")
    x = np.frombuffer(sound, "<i2").astype(np.float32)
    y = np.interp(np.linspace(0, len(x) - 1, int(len(x) * 16000 / rate)), np.arange(len(x)), x).astype("<i2").tobytes()
    out["voice_seconds"] = round(len(x) / rate, 2)
    out["heard"] = h.listen(y)
    t = time.time()
    out["answer"] = h.answer(out["heard"] or "Hi!")
    out["seconds"] = round(time.time() - t, 2)
    out["sum"] = sums("What's 12 times 7?")
    print("TRY", json.dumps(out), flush=True)
    return 0


if __name__ == "__main__":
    if "--try" in sys.argv:
        sys.exit(try_out())
    sys.exit(Gus().run())
