"""Drive SansasOS inside QEMU: screenshots, clicks, keys and serial-log checks."""
import json, os, re, socket, subprocess, tempfile, threading, time, shutil

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ISO = os.path.join(ROOT, "dist", "SansasOS.iso")
KEYS = {" ": "spc", "\n": "ret", "-": "minus", "=": "equal", ".": "dot", ",": "comma", "/": "slash", ";": "semicolon", "'": "apostrophe",
        "\\": "backslash", "[": "bracket_left", "]": "bracket_right", "`": "grave_accent"}
SHIFT = {"!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0", "_": "-", "+": "=", ":": ";", '"': "'", "?": "/", "<": ",", ">": ".", "{": "[", "}": "]", "|": "\\", "~": "`"}

class VM:
    def __init__(self, disk=None, iso=ISO, mem=512, bus="ide", net="pcnet", extra=(), w=480, h=800, boot="d", vga="std", resolv=None):
        self.dir = tempfile.mkdtemp(prefix="sansas-"); self.w, self.h = w, h
        self.log = os.path.join(self.dir, "serial.log"); qmp = os.path.join(self.dir, "qmp")
        a = ["qemu-system-i386", "-m", str(mem), "-cpu", "max", "-display", "none", "-vga", vga, "-chardev", "socket,id=ser,path=%s,server=on,wait=off,logfile=%s" % (os.path.join(self.dir, "ser"), self.log), "-serial", "chardev:ser", "-qmp", "unix:%s,server,nowait" % qmp, "-boot", boot, "-no-reboot" if "-reboot-ok" not in extra else "-no-shutdown", "-rtc", "base=localtime"]
        extra = [e for e in extra if e != "-reboot-ok"]
        if iso: a += ["-cdrom", iso] if bus == "ide" else ["-device", "ich9-ahci,id=ahci", "-drive", "id=cd,file=%s,if=none,media=cdrom,readonly=on" % iso, "-device", "ide-cd,drive=cd,bus=ahci.1"]
        if disk and bus == "ide": a += ["-drive", "file=%s,format=raw,if=ide,index=0,cache=unsafe" % disk]
        elif disk: a += ([] if iso else ["-device", "ich9-ahci,id=ahci"]) + ["-drive", "id=hd,file=%s,format=raw,if=none,cache=unsafe" % disk, "-device", "ide-hd,drive=hd,bus=ahci.0"]
        a += ["-netdev", "user,id=n0" + (net[1] if isinstance(net, tuple) else ""), "-device", (net[0] if isinstance(net, tuple) else net) + ",netdev=n0"] if net else ["-nic", "none"]
        if resolv: a = ["unshare", "-m", "sh", "-c", "mount --bind %s /etc/resolv.conf && exec \"$@\"" % resolv, "sh"] + a    # the guest's names are answered by our own test server
        self.p = subprocess.Popen(a + list(extra), stdout=subprocess.DEVNULL, stderr=open(os.path.join(self.dir, "err"), "w"))
        for _ in range(100):
            if os.path.exists(qmp): break
            time.sleep(0.05)
        self.s = socket.socket(socket.AF_UNIX); self.s.connect(qmp); self.f = self.s.makefile("rw"); self.f.readline(); self.cmd("qmp_capabilities")
        self.ser = socket.socket(socket.AF_UNIX); self.ser.connect(os.path.join(self.dir, "ser")); threading.Thread(target=self.drain, daemon=True).start()
    def cmd(self, name, **kw):
        self.f.write(json.dumps({"execute": name, "arguments": kw} if kw else {"execute": name}) + "\n"); self.f.flush()
        while True:
            r = json.loads(self.f.readline())
            if "return" in r: return r["return"]
            if "error" in r: raise RuntimeError(r["error"])
    def shot(self, path):
        self.cmd("screendump", filename=os.path.abspath(path), format="png"); return path
    def move(self, x, y):
        self.cmd("input-send-event", events=[{"type": "abs", "data": {"axis": "x", "value": int((x + 0.5) * 32768 / self.w)}}, {"type": "abs", "data": {"axis": "y", "value": int((y + 0.5) * 32768 / self.h)}}])
    def button(self, down): self.cmd("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": "left"}}])
    def click(self, x, y, wait=0.35, hold=0.06):
        self.move(x, y); time.sleep(0.05); self.button(True); time.sleep(hold); self.button(False); time.sleep(wait)
    def dblclick(self, x, y, wait=0.4): self.click(x, y, 0.08); self.click(x, y, wait)
    def drag(self, x0, y0, x1, y1, steps=8, wait=0.4):
        self.move(x0, y0); self.button(True)
        for i in range(1, steps + 1): self.move(x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps); time.sleep(0.03)
        self.button(False); time.sleep(wait)
    def key(self, *names, wait=0.12):
        self.cmd("send-key", keys=[{"type": "qcode", "data": n} for n in names], **{"hold-time": 40}); time.sleep(wait)
    def type(self, text):
        for c in text:
            if c in SHIFT: c = SHIFT[c]; self.key("shift", KEYS.get(c, c), wait=0.09)
            elif c.isupper(): self.key("shift", c.lower(), wait=0.09)
            else: self.key(KEYS.get(c, c), wait=0.09)
    def drain(self):
        """Keep the serial socket empty, otherwise the guest's log output stalls."""
        try:
            while self.ser.recv(65536): pass
        except OSError: pass
    def screen(self, timeout=6):
        """Text currently on screen as [(x, y, width, string)]."""
        n = self.text().count("[t-end]"); self.ser.send(b"t"); end = time.time() + timeout
        while self.text().count("[t-end]") <= n:
            if time.time() > end or self.p.poll() is not None: raise AssertionError("screen did not answer; log:\n" + self.text()[-800:])
            time.sleep(0.02)
        part = self.text().split("[t-start]")[-1].split("[t-end]")[0]
        return [(int(a), int(b), int(c), d) for a, b, c, d in re.findall(r"\[t\] (-?\d+) (-?\d+) (\d+) (.*)", part)]
    def find(self, label, timeout=6, exact=False):
        end = time.time() + timeout
        while True:
            hits = [t for t in self.screen() if (t[3] == label if exact else label in t[3])]
            if hits: return hits[-1]
            if time.time() > end: raise AssertionError("%r is not on screen: %s" % (label, [t[3] for t in self.screen()]))
            time.sleep(0.1)
    def tap(self, label, wait=0.35, exact=False, double=False, dy=0):
        x, y, w, _ = self.find(label, exact=exact); (self.dblclick if double else self.click)(x + w // 2, y + dy, wait)
    def text(self): return open(self.log, errors="replace").read() if os.path.exists(self.log) else ""
    def wait(self, pattern, timeout=15, count=1):
        end = time.time() + timeout
        while time.time() < end:
            if len(re.findall(pattern, self.text())) >= count: return True
            if self.p.poll() is not None: break
            time.sleep(0.05)
        raise AssertionError("no %r in the log; last lines:\n%s" % (pattern, self.text()[-1500:]))
    def alive(self): return self.p.poll() is None
    def close(self):
        try: self.cmd("quit")
        except Exception: pass
        try: self.p.wait(5)
        except Exception: self.p.kill()
        shutil.rmtree(self.dir, ignore_errors=True)
    def __enter__(self): return self
    def __exit__(self, *a): self.close()

def blank_disk(path, mb=512):
    with open(path, "wb") as f: f.truncate(mb << 20)
    return path
