#!/usr/bin/env python3
"""A small private internet for tests: a DNS server and web servers (plain and TLS) on this machine only.
servers.py DIR : makes a certificate authority in DIR and serves DIR/www until killed.
A folder in DIR/www with a dot in its name plays the site of that name (tests/web/sites has some made-up ones)."""
import gzip, html, http.server, os, socket, ssl, subprocess, sys, threading, time
try: import brotli
except ImportError: brotli = None
from urllib.parse import parse_qs, urlparse
D = sys.argv[1]; os.makedirs(D + "/www", exist_ok=True); os.chdir(D)
def sh(c): subprocess.run(c, shell=True, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
def cert(name, san, days="-days 30", ca="ca"):
    sh(f"openssl req -newkey rsa:2048 -nodes -keyout {name}.key -out {name}.csr -subj '/CN={san.split(",")[0]}' && printf 'subjectAltName=DNS:{san}\\n' > {name}.ext && openssl x509 -req -in {name}.csr -CA {ca}.pem -CAkey {ca}.key -CAcreateserial {days} -extfile {name}.ext -out {name}.crt && cat {name}.crt {ca}.pem > {name}.chain")
if not os.path.exists("ok.chain"):
    for c in ("ca", "bad"): sh(f"openssl req -x509 -newkey rsa:2048 -nodes -keyout {c}.key -out {c}.pem -days 3650 -subj '/CN=SansasOS test {c}' -addext 'basicConstraints=critical,CA:TRUE'")
    sh("openssl x509 -in ca.pem -outform DER -out ca.der"); cert("ok", "secure.test"); cert("evil", "evil.test", ca="bad"); cert("other", "someone-else.test")
PLAY = ["www.google.com"] + sorted(n for n in os.listdir("www") if "." in n and os.path.isdir("www/" + n))
cert("play", ",DNS:".join(PLAY))
class DNS(threading.Thread):
    def run(s):
        u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); u.bind(("127.0.0.1", 53))
        while True:
            q, a = u.recvfrom(600); n = q[12:].split(b"\0")[0]; name = ".".join(n[i + 1:i + 1 + n[i]].decode() for i in starts(n)); ok = name.endswith(".test") or name in PLAY; e = q[12:12 + len(n) + 5]
            u.sendto(q[:2] + (b"\x81\x80" if ok else b"\x81\x83") + b"\0\1" + (b"\0\1" if ok else b"\0\0") + b"\0\0\0\0" + e + (b"\xc0\x0c\0\1\0\1\0\0\0\x3c\0\4\x0a\0\2\2" if ok else b""), a); print("dns", name, ok, flush=True)
def starts(n):
    i = 0
    while i < len(n): yield i; i += n[i] + 1
class H(http.server.BaseHTTPRequestHandler):
    def setup(s): super().setup(); print("new connection", s.server.server_address[1], flush=True)
    protocol_version = "HTTP/1.1"
    def send(s, code, body=b"", **h):
        s.send_response(code)
        for k, v in h.items(): s.send_header(k.replace("_", "-"), v)
        if "Transfer_Encoding" not in h: s.send_header("Content-Length", str(len(body)))
        s.end_headers()
        if "Transfer_Encoding" in h: body = b"".join(b"%x\r\n%s\r\n" % (len(body[i:i + 7001]), body[i:i + 7001]) for i in range(0, len(body), 7001)) + b"0\r\n\r\n"
        s.wfile.write(body); s.done = getattr(s, "done", 0) + 1; s.close_connection = s.done >= 7                      # goes away without a word after a while, as real servers do
    def do_GET(s):
        p = s.path.split("?")[0]; T = "text/html; charset=utf-8"
        host = (s.headers.get("Host") or "").split(":")[0]; q = parse_qs(urlparse(s.path).query).get("q", [""])[0]
        if host == "www.google.com" and p == "/search": return s.send(200, b'<html><head><title>Google Search</title><noscript><meta http-equiv="refresh" content="0;url=/httpservice/retry/enablejs?sei=x"></noscript></head><body>Please click <a href="/httpservice/retry/enablejs?sei=x">here</a> if you are not redirected within a few seconds.</body></html>', Content_Type=T)
        if p == "/redir": return s.send(302, Location="/hello?from=redirect", Set_Cookie="taste=good; Path=/")
        if p == "/hello": return s.send(200, ("<title>Hello</title><h1>Hello phone</h1><p>path %s</p><p>cookie %s</p><p>agent %s</p>" % (s.path, s.headers.get("Cookie"), s.headers.get("User-Agent"))).encode(), Content_Type=T)
        if p == "/gzip": return s.send(200, gzip.compress(b"<h1>Packed</h1>" + b"<p>line</p>" * 3000), Content_Type=T, Content_Encoding="gzip", Transfer_Encoding="chunked")
        if p == "/br": return s.send(200, brotli.compress(b"<h1>Packed with br</h1>" + b"<p>line</p>" * 3000), Content_Type=T, Content_Encoding="br")
        if p == "/slow": time.sleep(20); return s.send(200, b"late")
        f = "www/" + host + p if host in PLAY and host != "www.google.com" else "www" + p
        if os.path.isdir(f): f = f.rstrip("/") + "/index.html"
        if os.path.isfile(f): return s.send(200, open(f, "rb").read(), Content_Type={"html": T, "png": "image/png", "css": "text/css", "apk": "application/vnd.android.package-archive", "txt": "text/plain", "js": "text/javascript", "mjs": "text/javascript", "json": "application/json", "svg": "image/svg+xml", "jpg": "image/jpeg", "gif": "image/gif", "webp": "image/webp", "woff2": "font/woff2", "ttf": "font/ttf", "mp3": "audio/mpeg", "ogg": "audio/ogg", "wav": "audio/wav"}.get(f.rsplit(".", 1)[-1], T if host in PLAY else "application/octet-stream"))
        s.send(404, b"<h1>Not here</h1>", Content_Type=T)
    def do_POST(s): b = s.rfile.read(int(s.headers.get("Content-Length", 0))); s.send(200, b"<h1>Posted</h1><p>" + b + b"</p>", Content_Type="text/html")
    def log_message(s, f, *a): print(s.server.server_port, f % a, flush=True)
def ctx(name): c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(name + ".chain", name + ".key"); return c
def serve(port, name=None):
    v = http.server.ThreadingHTTPServer(("127.0.0.1", port), H)
    if name: c = ctx(name); c.sni_callback = lambda k, n, _: setattr(k, "context", ctx("play")) if n in PLAY and name == "ok" else None; v.socket = c.wrap_socket(v.socket, server_side=True, do_handshake_on_connect=False)
    threading.Thread(target=v.serve_forever, daemon=True).start()
DNS(daemon=True).start(); serve(80); serve(443, "ok"); serve(8443, "evil"); serve(9443, "other"); print("ready", flush=True)
while True: time.sleep(60)
