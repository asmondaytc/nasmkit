#!/usr/bin/env python3
"""httpd_check.py PORT WWW LOG - drive apps/httpd (started by net.sh with
-t 2 on directory WWW, log in LOG) and print one line per check:
"ok NAME" or "bad NAME: DETAILS". WWW's files are made by net.sh."""
import hashlib, http.client, os, socket, sys, time, urllib.request, urllib.error

PORT, WWW, LOG = int(sys.argv[1]), sys.argv[2], sys.argv[3]
URL = f"http://127.0.0.1:{PORT}"

def report(name, cond, detail=""):
    print(f"ok {name}" if cond else f"bad {name}: {detail}", flush=True)

def get(path):
    """urllib GET -> (status, headers, body)"""
    try:
        with urllib.request.urlopen(URL + path, timeout=10) as r:
            return r.status, r.headers, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.headers, e.read()

def raw(data, timeout=10):
    """send bytes on a new connection, read until the server closes"""
    s = socket.create_connection(("127.0.0.1", PORT), timeout=timeout)
    s.sendall(data)
    out = b""
    while True:
        try:
            d = s.recv(65536)
        except (ConnectionResetError, socket.timeout):
            break
        if not d:
            break
        out += d
    s.close()
    return out

def status_of(resp):
    try:
        return int(resp.split(b" ", 2)[1])
    except Exception:
        return None

def read_response(f, head=False):
    """one response from a file object: (status, headers dict, body)"""
    line = f.readline()
    st = int(line.split()[1])
    hdrs = {}
    while True:
        h = f.readline().rstrip(b"\r\n")
        if not h:
            break
        k, v = h.split(b":", 1)
        hdrs[k.strip().lower().decode()] = v.strip().decode()
    body = b"" if head else f.read(int(hdrs.get("content-length", 0)))
    return st, hdrs, body

def file(name):
    return open(os.path.join(WWW, name), "rb").read()

# ---- content and headers ----
st, h, body = get("/")
report("GET / serves index.html with its headers",
       st == 200 and body == file("index.html") and h["Content-Type"] == "text/html; charset=utf-8"
       and h["Content-Length"] == str(len(body)) and h["Server"] == "nasmkit-httpd",
       f"{st} {dict(h)}")
types = {"/style.css": "text/css; charset=utf-8", "/data.json": "application/json",
         "/PIC.PNG": "image/png", "/noext": "application/octet-stream",
         "/notes.tar.gz": "application/gzip", "/prog.asm": "text/plain; charset=utf-8",
         "/sub/page.HTM": "text/html; charset=utf-8", "/x.unknownext": "application/octet-stream"}
bad_types = []
for p, t in types.items():
    st, h, body = get(p)
    if st != 200 or h["Content-Type"] != t or body != file(p[1:]):
        bad_types.append(f"{p}: {st} {h.get('Content-Type')}")
report(f"Content-Type by extension ({len(types)} files, any case)", not bad_types, bad_types)

st, h, body = get("/missing.html")
report("404 for a missing file", st == 404 and b"404 Not Found" in body and h["Content-Type"].startswith("text/html"), st)
st, h, body = get("/sub/missing/deeper.txt")
report("404 below a missing directory", st == 404, st)
st, h, body = get("/index.html/x")
report("404 for a file used as a directory", st == 404, st)

r = raw(b"HEAD /index.html HTTP/1.0\r\n\r\n")
head, _, rest = r.partition(b"\r\n\r\n")
report("HEAD: headers only", status_of(r) == 200 and rest == b""
       and f"Content-Length: {len(file('index.html'))}".encode() in head, r[:200])

r = raw(b"GET /sub HTTP/1.0\r\n\r\n")
report("a directory without / is redirected (301, Location)",
       status_of(r) == 301 and b"\r\nLocation: /sub/\r\n" in r, r[:300])
r = raw(b"GET /sub?x=1 HTTP/1.0\r\n\r\n")
report("the redirect drops the query", b"\r\nLocation: /sub/\r\n" in r, r[:300])

st, h, body = get("/withindex/")
report("a directory's index.html is served", st == 200 and body == file("withindex/index.html"), st)
st, h, body = get("/sub/")
expected_items = ['<li><a href="../">../</a></li>',
                  '<li><a href="a%20b%26%3Cc%3E%22.txt">a b&amp;&lt;c&gt;&quot;.txt</a></li>',
                  '<li><a href="deeper/">deeper/</a></li>',
                  '<li><a href="page.HTM">page.HTM</a></li>',
                  '<li><a href="z.txt">z.txt</a></li>']
text = body.decode()
pos = [text.find(i) for i in expected_items]
report("directory listing: names escaped, sorted, dirs marked",
       st == 200 and all(p >= 0 for p in pos) and pos == sorted(pos) and "<title>Index of /sub/</title>" in text,
       text)
st, h, body = get("/sub/a%20b%26%3Cc%3E%22.txt")
report("a percent-encoded file name", st == 200 and body == file('sub/a b&<c>".txt'), st)
st, h, body = get("/")
st2, h2, body2 = get("/empty/")
report("listing of an empty directory", st2 == 200 and body2.count(b"<li>") == 1, body2)

# listings that the old fixed buffers cut: 5000 entries (it stopped at 4096)
# and 600 long names that need escaping (a 1.4 MB page; it stopped at 1 MiB)
import re, urllib.parse
def listing_complete(d):
    st, h, body = get(f"/{d}/")
    names = sorted(os.listdir(os.path.join(WWW, d)), key=os.fsencode)
    hrefs = re.findall(rb'<li><a href="([^"]*)">', body)[1:]          # [0] is ../
    want = [urllib.parse.quote(n, safe="-._~").encode() for n in names]
    return (st == 200 and int(h["Content-Length"]) == len(body) and hrefs == want
            and body.endswith(b"</ul>\n</body></html>\n")), (st, len(body), len(hrefs), len(want))
ok_many, d_many = listing_complete("many")
report(f"a listing of {len(os.listdir(os.path.join(WWW, 'many')))} entries is complete and sorted", ok_many, d_many)
ok_long, d_long = listing_complete("long")
report(f"a listing page of {d_long[1] / 1e6:.1f} MB (600 long escaped names) is complete", ok_long and d_long[1] > 1048576, d_long)
r = raw(b"HEAD /long/ HTTP/1.0\r\n\r\n")
head, _, rest = r.partition(b"\r\n\r\n")
report("HEAD of a big listing: its length, no body",
       status_of(r) == 200 and f"Content-Length: {d_long[1]}".encode() in head and rest == b"", r[:300])

# ---- path traversal: never the secret, never outside WWW ----
secret = open(os.path.join(WWW, "..", "secret.txt"), "rb").read()
attempts = ["/../secret.txt", "/%2e%2e/secret.txt", "/%2E%2E%2Fsecret.txt", "/sub/../../secret.txt",
            "/sub/%2e%2e/%2e%2e/secret.txt", "/sub/..%2f..%2fsecret.txt", "/..", "/sub/..",
            "/./../secret.txt", "/sub/deeper/../../../secret.txt", "http://host/../secret.txt",
            "/%2e%2e%2f%2e%2e%2f%2e%2e%2fetc/passwd", "/..%5c..%5csecret.txt"]
wrong = []
for a in attempts:
    r = raw(f"GET {a} HTTP/1.0\r\n\r\n".encode())
    want = 404 if "%5c" in a else 403          # a backslash is just a name character
    if status_of(r) != want or secret in r:
        wrong.append(f"{a} -> {r[:40]!r}")
report(f"path traversal refused ({len(attempts)} attempts: ../, %2e%2e, %2f, absolute form)", not wrong, wrong)
wrong = []
for a in ["/etc/passwd", "//etc/passwd", "/" + WWW.lstrip("/") + "/../secret.txt"]:
    r = raw(f"GET {a} HTTP/1.0\r\n\r\n".encode())
    if status_of(r) not in (403, 404) or secret in r or b"root:" in r:
        wrong.append(f"{a} -> {r[:40]!r}")
report("absolute paths stay inside the served directory", not wrong, wrong)
r = raw(b"GET /link_out HTTP/1.0\r\n\r\n")
report("a symbolic link pointing outside is refused (openat2 RESOLVE_BENEATH)",
       status_of(r) == 403 and secret not in r, r[:80])
r = raw(b"GET /link_in HTTP/1.0\r\n\r\n")
report("a symbolic link inside the directory works", status_of(r) == 200 and r.endswith(file("index.html")), r[:80])

# ---- bad requests ----
cases = {b"HELLO\r\n\r\n": 400, b"GET /%zz HTTP/1.1\r\n\r\n": 400, b"GET noslash HTTP/1.1\r\n\r\n": 400,
         b"GET /%00 HTTP/1.1\r\n\r\n": 400, b"GET / HTTP/2.0\r\n\r\n": 505, b"GET /  HTTP/1.1\r\n\r\n": 400,
         b"GET / FOO\r\n\r\n": 400, b"DELETE / HTTP/1.1\r\n\r\n": 501,
         b"POST / HTTP/1.1\r\nContent-Length: 5\r\n\r\nhello": 501,
         b"GET /" + b"a" * 4100 + b" HTTP/1.1\r\n\r\n": 414,
         b"GET /" + b"%41" * 1300 + b" HTTP/1.1\r\n\r\n": 404}
wrong = []
for req, want in cases.items():
    r = raw(req)
    if status_of(r) != want:
        wrong.append(f"{req[:30]!r}: {r[:40]!r}")
report(f"bad requests get 400 / 414 / 501 / 505 ({len(cases)} cases)", not wrong, wrong)
r = raw(b"PUT /x HTTP/1.1\r\n\r\n")
report("501 says which methods work", b"\r\nAllow: GET, HEAD\r\n" in r, r[:200])

# ---- a large file, byte for byte ----
st, h, body = get("/big.bin")
big = file("big.bin")
report(f"large file ({len(big) // 1048576} MiB) arrives byte-identical",
       st == 200 and hashlib.sha256(body).digest() == hashlib.sha256(big).digest()
       and h["Content-Length"] == str(len(big)), f"{st} {len(body)}")

# ---- many requests ----
t = time.time()
bad_n = 0
for i in range(200):
    st, h, body = get(f"/sub/z.txt?n={i}")
    bad_n += st != 200 or body != file("sub/z.txt")
report(f"200 sequential requests ({time.time() - t:.1f} s)", bad_n == 0, bad_n)

# keep-alive: three requests on one connection, sent at once (pipelined)
s = socket.create_connection(("127.0.0.1", PORT), timeout=10)
s.sendall(b"GET /style.css HTTP/1.1\r\nHost: x\r\n\r\n" + b"HEAD /data.json HTTP/1.1\r\nHost: x\r\n\r\n"
          + b"GET /noext HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
f = s.makefile("rb")
r1 = read_response(f); r2 = read_response(f, head=True)
r3 = read_response(f)
closed = f.read() == b""
s.close()
report("keep-alive: 3 pipelined requests on one connection, then close",
       r1[0] == r3[0] == r2[0] == 200 and r1[2] == file("style.css") and r3[2] == file("noext")
       and r1[1]["connection"] == "keep-alive" and r3[1]["connection"] == "close" and closed,
       (r1[:2], r2[:2], r3[:2], closed))
conn = http.client.HTTPConnection("127.0.0.1", PORT, timeout=10)
ok_n = 0
for i in range(50):
    conn.request("GET", "/data.json")
    resp = conn.getresponse()
    ok_n += resp.status == 200 and resp.read() == file("data.json")
    if i == 0:
        first = conn.sock
report("keep-alive: 50 requests through http.client on one socket", ok_n == 50 and conn.sock is first, ok_n)
conn.close()
r = raw(b"GET /noext HTTP/1.0\r\n\r\n")
report("HTTP/1.0 closes after the response", b"Connection: close" in r and r.endswith(file("noext")), r[:200])
r = raw(b"GET /noext HTTP/1.0\r\nConnection: Keep-Alive\r\n\r\n", timeout=6)
report("HTTP/1.0 with Connection: keep-alive stays open (until -t runs out)",
       b"Connection: keep-alive" in r, r[:200])

# ---- slow clients ----
t = time.time()
s = socket.create_connection(("127.0.0.1", PORT), timeout=10)
for b in b"GET /sub/z.txt HTTP/1.0\r\n\r\n":
    s.send(bytes([b])); time.sleep(0.03)
data = b""
while True:
    d = s.recv(65536)
    if not d:
        break
    data += d
s.close()
report(f"a slow client (one byte every 30 ms, {time.time() - t:.1f} s) is served",
       status_of(data) == 200 and data.endswith(file("sub/z.txt")), data[:80])

stall = socket.create_connection(("127.0.0.1", PORT), timeout=10)
stall.sendall(b"GET /index.html HT")       # and then nothing
time.sleep(0.2)
t = time.time()
st, h, body = get("/index.html")
quick = time.time() - t
report(f"another client is served while one stalls ({quick * 1000:.0f} ms)", st == 200 and quick < 1, quick)
t = time.time()
try:
    gone = stall.recv(100) == b""
except ConnectionResetError:
    gone = True
waited = time.time() - t
report(f"the stalled client is dropped after the -t time ({waited + 0.2:.1f} s)", gone and waited < 5, waited)
stall.close()

# dribbling: a byte every 0.5 s never stalls one read for 2 s, but the
# whole request head must still arrive within 2 s
s = socket.create_connection(("127.0.0.1", PORT), timeout=10)
t = time.time(); dropped = False
try:
    for b in b"GET / HTTP/1.1\r\nX-Slow: " + b"y" * 20:
        s.send(bytes([b])); time.sleep(0.5)
        if time.time() - t > 8:
            break
except (BrokenPipeError, ConnectionResetError):
    dropped = True
if not dropped:
    try:
        dropped = s.recv(100) == b""
    except (ConnectionResetError, socket.timeout):
        dropped = True
report(f"a client dribbling one byte per 0.5 s is dropped too ({time.time() - t:.1f} s)",
       dropped and time.time() - t < 6, time.time() - t)
s.close()

# ---- the log ----
long_target = "x" * 3990                # a request line of 4006 bytes
raw(f"GET /{long_target} HTTP/1.0\r\n\r\n".encode())
time.sleep(0.3)
log = open(LOG).read().splitlines()
want = [f'127.0.0.1 "GET /data.json HTTP/1.1" 200 {len(file("data.json"))}',
        '127.0.0.1 "GET /missing.html HTTP/1.1" 404 107',
        '127.0.0.1 "GET /../secret.txt HTTP/1.0" 403 107',
        '127.0.0.1 "HELLO" 400 111',
        f'127.0.0.1 "GET /{long_target} HTTP/1.0" 404 107']
missing = [w for w in want if w not in log]
report("one log line per request (address, request line, status, length; a 4 KB request line whole)", not missing, [m[:100] for m in missing])
