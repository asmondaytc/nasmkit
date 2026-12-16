# tests/checks/net.sh - net.inc, apps/httpd and examples/http_get
# (sourced by tests/run.sh). No internet needed: DNS questions go to a fake
# server on 127.0.0.1 (tests/fake_dns.py), web requests to our own httpd.
# Every server is started here, on a port the kernel picks, and killed here
# by its PID.
echo "== networking (net.inc, httpd, http_get)"
NT=tests/build/net_test
N="$TMP/net"; mkdir -p "$N"
net_pids=()

# ---- ip_parse / ip_format against Python's ipaddress ----
python3 -I - "$N" <<'PY'
import ipaddress, random, sys
d = sys.argv[1]; R = random.Random(7)
cases = ["127.0.0.1", "0.0.0.0", "255.255.255.255", "1.2.3.4", "10.0.0.1", "192.168.1.255",
         "256.1.1.1", "1.2.3", "1.2.3.4.5", "1.2.3.4.", ".1.2.3.4", "01.2.3.4", "1.2.3.04", "1.2.3.00",
         "1..2.3", "", ".", "...", "a.b.c.d", "1.2.3.4 ", " 1.2.3.4", "1.2.3.-4", "1.2.3.+4",
         "1000.1.1.1", "0x7f.0.0.1", "127.1", "4294967295", "1.2.3.255a", "99.99.99.99", "199.255.0.9"]
for _ in range(3000):
    k = R.random()
    if k < 0.4:     # valid
        s = ".".join(str(R.randint(0, 255)) for _ in range(4))
    elif k < 0.7:   # a valid one, slightly broken
        s = list(".".join(str(R.randint(0, 255)) for _ in range(4)))
        i = R.randrange(len(s) + 1)
        op = R.randrange(3)
        if op == 0: s.insert(i, R.choice("0123456789.x -"))
        elif op == 1 and i < len(s): del s[i]
        elif i < len(s): s[i] = R.choice("0123456789.")
        s = "".join(s)
    else:           # random characters
        s = "".join(R.choice("0123456789..") for _ in range(R.randint(0, 17)))
    cases.append(s)
exp = []
for s in cases:
    try:
        a = ipaddress.IPv4Address(s)
        exp.append("ok %08x %s %d" % (int.from_bytes(a.packed, "little"), a, len(str(a))))
    except ValueError:
        exp.append("bad")
open(d + "/ip.in", "w").write("\n".join(cases) + "\n")
open(d + "/ip.expected", "w").write("\n".join(exp) + "\n")
PY
if diff <($NT ip < "$N/ip.in") "$N/ip.expected" > "$N/d"; then
  ok "ip_parse / ip_format match Python's ipaddress on $(wc -l < "$N/ip.in") strings"
else bad "ip_parse vs ipaddress" "$(head -6 "$N/d")"; fi

# ---- the fake DNS server ----
python3 -I tests/fake_dns.py "$N/dnsport" 2> "$N/dns.log" & net_pids+=($!)
for _ in $(seq 50); do [[ -s "$N/dnsport" ]] && break; sleep 0.1; done
DNSPORT=$(cat "$N/dnsport" 2>/dev/null)
printf '# test resolver\nsearch example.org\nnameserver ::1\nnameserver 127.0.0.1:%s\nnameserver 10.255.255.1\noptions ndots:1 timeout:1 attempts:2\n' "$DNSPORT" > "$N/resolv.conf"
printf 'nameserver 127.0.0.1:%s\noptions timeout:1 attempts:1\n' "$DNSPORT" > "$N/resolv1.conf"

# ---- resolve: hosts files ----
printf '# a hosts file with the usual oddities\n127.0.0.1\tlocalhost\n10.0.0.5   alpha alpha.example ALIAS-Mixed   # comment\n::1 ip6only\n10.0.0.6 ip6only dup\n10.0.0.7 dup\n   10.0.0.8\t indented\n999.1.1.1 badaddr\n10.0.0.9 #commented\n\n10.0.0.10 last-no-newline' > "$N/hosts"
out=$(NK_HOSTS="$N/hosts" NK_RESOLV_CONF="$N/resolv.conf" $NT resolve alpha alpha.example alias-mixed ALIAS-MIXED alpha. ip6only dup indented badaddr commented last-no-newline alph 10.1.1.1)
want='alpha 10.0.0.5
alpha.example 10.0.0.5
alias-mixed 10.0.0.5
ALIAS-MIXED 10.0.0.5
alpha. 10.0.0.5
ip6only 10.0.0.6
dup 10.0.0.6
indented 10.0.0.8
badaddr error 2
commented error 2
last-no-newline 10.0.0.10
alph error 2
10.1.1.1 10.1.1.1'
[[ "$out" == "$want" ]] && ok "resolve: hosts file (comments, aliases, case, first match, IPv6 lines skipped)" || bad "resolve hosts file" "$out"
# the real /etc/hosts, against a Python reading of it
python3 -I - > "$N/hosts.expected" <<'PY'
import ipaddress
seen = {}
try: lines = open("/etc/hosts").read().splitlines()
except OSError: lines = []
for l in lines:
    w = l.split("#")[0].split()
    if len(w) < 2: continue
    try: ipaddress.IPv4Address(w[0])
    except ValueError: continue
    for n in w[1:]:
        seen.setdefault(n.lower(), w[0])
for n, a in seen.items():
    print(n, a)
PY
if [[ -s "$N/hosts.expected" ]]; then
  out=$(NK_RESOLV_CONF="$N/resolv1.conf" $NT resolve $(cut -d' ' -f1 "$N/hosts.expected"))
  [[ "$out" == "$(cat "$N/hosts.expected")" ]] && ok "resolve: every IPv4 name in /etc/hosts ($(wc -l < "$N/hosts.expected"))" || bad "resolve /etc/hosts" "$out"
else skp "resolve /etc/hosts" "no IPv4 entries"; fi

# ---- resolve: DNS ----
if [[ -n "$DNSPORT" ]]; then
  SECONDS_START=$(date +%s%N)
  out=$(NK_HOSTS=/dev/null NK_RESOLV_CONF="$N/resolv.conf" $NT resolve a.test ALIAS.Test. two.test nx.test nodata.test fail.test wrongid.test retry.test broken.test other.test bad..name)
  want='a.test 10.1.2.3
ALIAS.Test. 10.9.8.7
two.test 10.0.0.1
nx.test error 2
nodata.test error 2
fail.test error 5
wrongid.test 10.4.4.4
retry.test 10.5.5.5
broken.test error 5
other.test error 2
bad..name error 22'
  [[ "$out" == "$want" ]] && ok "resolve: DNS answers, CNAME then A, NXDOMAIN, no data, SERVFAIL, wrong id ignored, retry, broken reply" || bad "resolve DNS" "$out"
  t0=$(date +%s%N)
  out=$(NK_HOSTS=/dev/null NK_RESOLV_CONF="$N/resolv.conf" $NT resolve silent.test)
  ms=$(( ($(date +%s%N) - t0) / 1000000 ))
  [[ "$out" == "silent.test error 110" && $ms -ge 1900 && $ms -lt 4000 ]] && ok "resolve: no answer -> ETIMEDOUT after timeout:1 x attempts:2 (${ms} ms)" || bad "resolve timeout" "$out ${ms}ms"
  grep -q "query silent.test #2" "$N/dns.log" && ok "resolve: the query was sent twice" || bad "resolve retry count" "$(cat "$N/dns.log")"
  # a server that is not there: the ICMP "port unreachable" ends it at once
  python3 -I -c "import socket; s=socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind(('127.0.0.1',0)); print(s.getsockname()[1])" > "$N/freeport"
  printf 'nameserver 127.0.0.1:%s\n' "$(cat "$N/freeport")" > "$N/resolv-none.conf"
  out=$(NK_HOSTS=/dev/null NK_RESOLV_CONF="$N/resolv-none.conf" timeout 10 $NT resolve a.test)
  [[ "$out" == "a.test error 111" ]] && ok "resolve: no server listening -> ECONNREFUSED" || bad "resolve no server" "$out"
else bad "fake DNS server" "it did not start: $(cat "$N/dns.log")"; fi

# ---- TCP: one process as client and server ----
out=$(timeout 30 $NT loop 2>&1)
want='listen: got a port
accept: peer 127.0.0.1
accept: peer port is set
line 1: hello'$'\r''
line 2: world
sock_recv with nothing to read: error 110 (ETIMEDOUT = 110)
received 4194304 bytes, checksum 534773760
send to a closed peer: EPIPE or ECONNRESET, no SIGPIPE'
[[ "$out" == "$want" ]] && ok "tcp_listen/accept/connect, read_line on a socket, 4 MiB send_all, recv timeout, EPIPE" || bad "net loop" "$out"
python3 -I -c "print(sum((i ^ (i >> 3)) & 255 for i in range(4 << 20)))" | grep -qx 534773760 && ok "the 4 MiB checksum is the one Python computes" || bad "checksum model"
out=$($NT connect 127.0.0.1 "$(cat "$N/freeport" 2>/dev/null || echo 1)" 1000)
[[ "$out" == "error 111 "* ]] && ok "tcp_connect to a closed port -> ECONNREFUSED" || bad "connect refused" "$out"
out=$(timeout 10 $NT connect 192.0.2.1 80 300)       # TEST-NET-1: never answers
ms=${out##* }
[[ ( "$out" == "error 110 "* && $ms -ge 280 && $ms -lt 1500 ) || "$out" == "error 101 "* || "$out" == "error 113 "* ]] \
  && ok "tcp_connect timeout (300 ms) or no route: $out" || bad "connect timeout" "$out"
out=$(NK_HOSTS=/dev/null NK_RESOLV_CONF="$N/resolv.conf" $NT connect nx.test 80 1000)
[[ "$out" == "error 2 "* ]] && ok "tcp_connect to an unknown name -> ENOENT" || bad "connect unknown" "$out"

# ---- httpd ----
if out=$(tools/nkbuild apps/httpd 2>&1); then ok "apps/httpd builds"; else bad "apps/httpd builds" "$(echo "$out" | tail -5)"; fi
W="$N/www"; mkdir -p "$W/sub/deeper" "$W/empty" "$W/withindex"
echo "the secret outside the served directory" > "$N/secret.txt"
printf '<!DOCTYPE html>\n<h1>nasmkit httpd test</h1>\n' > "$W/index.html"
echo "body { color: red }" > "$W/style.css"
echo '{"a": 1}' > "$W/data.json"
printf '\x89PNG\r\n\x1a\n' > "$W/PIC.PNG"
echo "no extension" > "$W/noext"
echo "zipped?" > "$W/notes.tar.gz"
echo "    mov rax, 60" > "$W/prog.asm"
echo "?" > "$W/x.unknownext"
echo "<p>sub page</p>" > "$W/sub/page.HTM"
echo "zzz" > "$W/sub/z.txt"
echo "odd name" > "$W/sub/a b&<c>\".txt"
echo "<p>index of withindex</p>" > "$W/withindex/index.html"
ln -s ../secret.txt "$W/link_out"
ln -s index.html "$W/link_in"
head -c $((5 * 1024 * 1024 + 123)) /dev/urandom > "$W/big.bin"
mkdir -p "$W/many" "$W/long"                    # listings over the old limits
(cd "$W/many" && seq -f "f%04g" 0 4999 | xargs touch)
python3 -I -c "import os, sys
for i in range(600): open(os.path.join(sys.argv[1], '%03d ' % i + '&<>' * 83), 'w').close()" "$W/long"
apps/httpd/build/httpd -p 0 -t 2 "$W" > "$N/httpd.log" 2>&1 & HPID=$!; net_pids+=($HPID)
for _ in $(seq 50); do grep -q "serving" "$N/httpd.log" 2>/dev/null && break; sleep 0.1; done
HPORT=$(sed -n 's|.*http://127.0.0.1:\([0-9]*\)/$|\1|p' "$N/httpd.log" | head -1)
if [[ -n "$HPORT" ]]; then
  ok "httpd -p 0 starts and prints the port it got"
  while IFS= read -r line; do
    case "$line" in
      "ok "*) ok "httpd: ${line#ok }" ;;
      "bad "*) bad "httpd: ${line#bad }" ;;
      *) bad "httpd check output" "$line" ;;
    esac
  done < <(timeout 180 python3 -I tests/httpd_check.py "$HPORT" "$W" "$N/httpd.log" 2>&1)
  # http_get against it
  out=$(examples/build/http_get "127.0.0.1:$HPORT" /sub/z.txt); rc=$?
  [[ $rc -eq 0 && "$out" == $'HTTP/1.1 200 OK\r\nServer: nasmkit-httpd\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: 4\r\nConnection: close\r\n\r\nzzz' ]] \
    && ok "http_get prints the whole response" || bad "http_get" "rc=$rc $out"
  examples/build/http_get "127.0.0.1:$HPORT" /big.bin > "$N/big.out"; rc=$?
  python3 -I -c "import sys; a = open(sys.argv[1], 'rb').read(); sys.exit(a[a.index(b'\r\n\r\n') + 4:] != open(sys.argv[2], 'rb').read())" "$N/big.out" "$W/big.bin" && [[ $rc -eq 0 ]] \
    && ok "http_get: a 5 MiB body arrives intact" || bad "http_get big file" "rc=$rc"
  printf '127.0.0.1 webhost\n' > "$N/hosts2"
  out=$(NK_HOSTS="$N/hosts2" examples/build/http_get "webhost:$HPORT" /missing >/dev/null 2>&1; echo $?)
  [[ "$out" == 1 ]] && ok "http_get: a name from the hosts file; exit status 1 on 404" || bad "http_get 404" "$out"
  out=$(NK_HOSTS=/dev/null NK_RESOLV_CONF="$N/resolv.conf" examples/build/http_get nx.test 2>&1)
  [[ "$out" == "http_get: nx.test: no such host" ]] && ok "http_get: unknown host" || bad "http_get unknown host" "$out"
else
  bad "httpd starts" "$(cat "$N/httpd.log")"
fi
out=$(apps/httpd/build/httpd -p 99999 2>&1); rc=$?
[[ $rc -eq 2 && "$out" == "httpd: option -p: '99999' is out of range (0 to 65535)"$'\n'"usage: httpd [options] [DIR]"* ]] && ok "httpd: a bad port is named, then the usage line (exit 2)" || bad "httpd bad port" "rc=$rc $out"
out=$(apps/httpd/build/httpd -p 0 "$N/nonexistent" 2>&1); [[ $? -eq 1 && "$out" == *"No such file or directory"* ]] && ok "httpd: a missing directory is reported" || bad "httpd missing dir" "$out"

# ---- httpd -c FILE: a configuration file ----
H=apps/httpd/build/httpd
C="$N/conf"; mkdir -p "$C"
# start_httpd LOG ARGS... -> HPORT2 = the port it printed (empty if it did not start)
start_httpd() {
  local log=$1; shift
  $H "$@" > "$log" 2>&1 & net_pids+=($!)
  for _ in $(seq 50); do grep -q "serving" "$log" 2>/dev/null && break; sleep 0.1; done
  HPORT2=$(sed -n 's|.*http://127.0.0.1:\([0-9]*\)/$|\1|p' "$log" | head -1)
}
free_port() { python3 -I -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }
http_status() { python3 -I -c "import sys, urllib.request, urllib.error
try: print(urllib.request.urlopen(sys.argv[1], timeout=5).status)
except urllib.error.HTTPError as e: print(e.code)" "http://127.0.0.1:$1$2"; }
P1=$(free_port)
printf '; httpd test configuration\nport = %s\nbind = 127.0.0.1\nroot = ../www          ; relative: to this file'"'"'s directory\ntimeout = 2\nlisting = no\nlog = %s\n' "$P1" "$C/access.log" > "$C/httpd.ini"
start_httpd "$C/out1" -c "$C/httpd.ini"
if [[ "$HPORT2" == "$P1" ]] && grep -qxF "httpd: serving $C/../www on http://127.0.0.1:$P1/" "$C/out1"; then
  a=$(http_status "$P1" /index.html); b=$(http_status "$P1" /sub/); c=$(http_status "$P1" /withindex/)
  sleep 0.2
  [[ "$a $b $c" == "200 403 200" && $(grep -c '"GET /sub/ HTTP/1.1" 403 ' "$C/access.log") == 1 && $(wc -l < "$C/out1") == 1 ]] \
    && ok "httpd -c: port, root (relative to the file), listing = no, log = FILE are used" \
    || bad "httpd -c values" "$a $b $c; log: $(cat "$C/access.log"); out: $(cat "$C/out1")"
else
  bad "httpd -c starts on the port of the file" "$(cat "$C/out1")"
fi
P2=$(free_port)
start_httpd "$C/out2" -c "$C/httpd.ini" -p "$P2" --log "$C/other.log" "$W/sub"
if [[ "$HPORT2" == "$P2" ]] && grep -qF "httpd: serving $W/sub on " "$C/out2"; then
  a=$(http_status "$P2" /z.txt); sleep 0.2
  [[ "$a" == 200 && $(grep -c '"GET /z.txt HTTP/1.1" 200 4' "$C/other.log") == 1 ]] \
    && ok "httpd -c: options on the command line win (-p, --log, DIR)" || bad "httpd command line wins" "$a $(cat "$C/other.log")"
else
  bad "httpd -c with -p and DIR" "$(cat "$C/out2")"
fi
start_httpd "$C/out3" -c "$C/httpd.ini" -p 0 -q
a=$(http_status "$HPORT2" /index.html); sleep 0.2
[[ "$a" == 200 && $(grep -c . "$C/access.log") == 3 && $(wc -l < "$C/out3") == 1 ]] \
  && ok "httpd -c with -q: no log at all" || bad "httpd -q" "$a; log: $(cat "$C/access.log"); out: $(cat "$C/out3")"
printf 'port = 0\ncolour = blue\n[extra]\nport = 1\n' > "$C/unknown.ini"
start_httpd "$C/out4" -c "$C/unknown.ini" "$W"
want="httpd: $C/unknown.ini:2: warning: unknown key \"colour\" (ignored)
httpd: $C/unknown.ini:4: warning: unknown key \"port\" in [extra] (ignored)"
[[ -n "$HPORT2" && "$(head -2 "$C/out4")" == "$want" ]] \
  && ok "httpd -c: unknown keys give a warning with FILE:LINE, then it runs" || bad "httpd unknown keys" "$(cat "$C/out4")"
# bad values: a message with FILE:LINE and the key, exit 2, no server
badcase() {   # badcase "line" "expected message"
  printf '; bad\nlisting = yes\n%s\n' "$1" > "$C/bad.ini"
  local out; out=$($H -c "$C/bad.ini" -p 0 "$W" 2>&1 </dev/null); local rc=$?
  [[ $rc -eq 2 && "$out" == "httpd: $C/bad.ini:3: $2" ]] || echo "rc=$rc [$1] $out"
}
wrong=$(
  badcase "port = 70000" 'port: bad value "70000" (want a port number, 0-65535)'
  badcase "port = 80x" 'port: bad value "80x" (want a port number, 0-65535)'
  badcase "timeout = 0" 'timeout: bad value "0" (want seconds, 1-3600)'
  badcase "bind = 1.2.3" 'bind: bad value "1.2.3" (want an IPv4 address like 0.0.0.0)'
  badcase "listing = maybe" 'listing: bad value "maybe" (want yes or no)'
  badcase "log =" 'log: bad value "" (want yes, no or a file name)'
  badcase "root =" 'root: bad value "" (want a directory)'
  badcase "just words" 'not a setting (want key = value)'
)
[[ -z "$wrong" ]] && ok "httpd -c: bad values and lines are named with FILE:LINE and the key, exit 2 (8 cases)" || bad "httpd bad config values" "$wrong"
out=$($H -c "$C/nosuch.ini" 2>&1); rc=$?
[[ $rc -eq 2 && "$out" == "httpd: $C/nosuch.ini: No such file or directory" ]] && ok "httpd -c: a missing file is reported (exit 2)" || bad "httpd missing config" "rc=$rc $out"
unset -f start_httpd free_port http_status badcase; unset H C P1 P2 HPORT2 want wrong

# ---- stop everything started here ----
for p in "${net_pids[@]}"; do
  pkill -P "$p" 2>/dev/null           # httpd's connection children
  kill "$p" 2>/dev/null
  wait "$p" 2>/dev/null
done
unset net_pids HPID HPORT DNSPORT W N NT
