#!/usr/bin/env bash
# nasmkit test suite: builds everything and checks each layer.
#   tests/run.sh   (or: make test)
set -uo pipefail
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
cd "$ROOT"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
B=examples/build
pass=0; failn=0; skip=0
ok()   { echo "  PASS  $1"; pass=$((pass+1)); }
bad()  { echo "  FAIL  $1"; [[ -n "${2:-}" ]] && echo "$2" | sed 's/^/        /'; failn=$((failn+1)); }
skp()  { echo "  SKIP  $1 ($2)"; skip=$((skip+1)); }
check() { local name=$1; shift; local out; if out=$("$@" 2>&1); then ok "$name"; else bad "$name" "$out"; fi; }
# Optional libraries (ncurses, GTK, SDL2): the checks of a program that needs
# one whose development files pkg-config does not find skip (the Makefile
# skips building it the same way).
have() { pkg-config --exists "$1"; }
missing_lib() {   # missing_lib FILE-OR-DIR...: the first missing library they need ("" = none)
  local i p
  for i in $(grep -rhE --include='*.asm' --include='*.inc' '^[[:space:]]*%include[[:space:]]+"(ncurses|gtk|sdl2|game)\.inc"' "$@" 2>/dev/null \
             | sed -E 's/.*"([a-z0-9]+)\.inc".*/\1/' | sort -u); do
    case $i in ncurses) p=ncursesw;; gtk) p=gtk+-3.0;; *) p=sdl2;; esac
    have $p || { echo $p; return; }
  done
}

echo "== build"
if out=$(make -s all 2>&1 && for t in tests/*_test.asm; do [[ -n "$(missing_lib "$t")" ]] || tools/nkbuild "$t" || exit 1; done 2>&1); then ok "make + nkbuild"; else bad "build" "$out"; echo "$failn failed"; exit 1; fi
for t in tests/*_test.asm; do m=$(missing_lib "$t"); [[ -z "$m" ]] || skp "$(basename "$t" .asm) (and its checks)" "no $m"; done

echo "== templates"
for t in templates/*.asm; do
  n=$(basename "$t" .asm)
  [[ "$n" == *_test ]] && continue          # a template's tests, made with it
  m=$(missing_lib "$t"); [[ -z "$m" ]] || { skp "template $n builds" "no $m"; continue; }
  if tools/nknew "$n" "$TMP/tpl/t_$n.asm" >/dev/null && out=$(tools/nkbuild "$TMP/tpl/t_$n.asm" 2>&1); then ok "template $n builds"; else bad "template $n builds" "$out"; fi
done
[[ "$("$TMP/tpl/build/t_plain")" == "Hello from t_plain" ]] && ok "template name substitution" || bad "template name substitution"
# cli: options, files, and its test file
printf 'a\nb\nc' > "$TMP/tpl/three.txt"
out=$("$TMP/tpl/build/t_cli" "$TMP/tpl/three.txt" "$TMP/tpl/nosuch" 2>&1); rc=$?
[[ $rc -eq 1 && "$out" == *"3 $TMP/tpl/three.txt"*"t_cli: $TMP/tpl/nosuch: No such file or directory"*"3 total"* ]] && ok "template cli: counts lines, reports a missing file, exit 1" || bad "template cli" "rc=$rc $out"
out=$("$TMP/tpl/build/t_cli" 2>&1); rc=$?; [[ $rc -eq 2 && "$out" == "t_cli: missing operand"* ]] && ok "template cli: options and usage from opts.inc" || bad "template cli usage" "rc=$rc $out"
out=$(cd "$TMP/tpl" && "$ROOT/tools/nk" test t_cli.asm 2>&1); rc=$?
[[ $rc -eq 0 && "$out" == *"3 tests: 3 passed, 0 failed"* ]] && ok "template cli comes with a test file that passes (nknew makes NAME_test.asm)" || bad "template cli tests" "rc=$rc $out"
out=$("$TMP/tpl/build/t_worker" 100000 2>&1)
[[ "$out" == "9592 primes below 100000, "*" threads, "*" ms" ]] && ok "template worker: parallel_for gives the right count (9592 primes below 100000)" || bad "template worker" "$out"
"$TMP/tpl/build/t_server" -p 0 -j 2 2>"$TMP/tpl/srv.log" & srv=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do grep -q "listening on port" "$TMP/tpl/srv.log" 2>/dev/null && break; sleep 0.2; done
sport=$(sed -n 's/.*listening on port \([0-9]*\).*/\1/p' "$TMP/tpl/srv.log")
out=$(python3 -I -c '
import socket, sys, threading
port = int(sys.argv[1]); good = []
def client(i):
    s = socket.create_connection(("127.0.0.1", port)); f = s.makefile("rwb")
    ok = True
    for j in range(20):
        f.write(b"line %d of %d\n" % (j, i)); f.flush()
        ok = ok and f.readline() == b"LINE %d OF %d\n" % (j, i)
    s.close(); good.append(ok)
ts = [threading.Thread(target=client, args=(i,)) for i in range(5)]
[t.start() for t in ts]; [t.join(timeout=10) for t in ts]
print(sum(good))' "$sport" 2>&1)
kill $srv 2>/dev/null; wait $srv 2>/dev/null
[[ "$out" == "5" ]] && ok "template server: 5 clients at once, every line back in capitals" || bad "template server" "port=$sport $out"

echo "== io / syscalls"
out=$(tests/build/fmt_test 2>"$TMP/err"); rc=$?
if diff <(echo "$out") tests/fmt_test.expected >"$TMP/d"; then ok "number/string formatting"; else bad "number/string formatting" "$(cat "$TMP/d")"; fi
err=$(cat "$TMP/err")
[[ "$err" == $'No such file or directory\nclose: Bad file descriptor (errno 9)' ]] && ok "errno messages" || bad "errno messages" "$err"
[[ $rc -eq 1 ]] && ok "or_die exit status" || bad "or_die exit status" "rc=$rc"

out=$(tests/build/ccallf_test 2>&1)
[[ "$out" == "$(cat tests/ccallf_test.expected)" ]] && ok "ccallf double arguments" || bad "ccallf double arguments" "$out"

echo "== proc and control flow"
out=$(tests/build/proc_test 2>&1)
if diff <(echo "$out") tests/proc_test.expected >"$TMP/d"; then ok "proc/local/uses/.if/.while/.repeat"; else bad "proc/local/uses/.if/.while/.repeat" "$(cat "$TMP/d")"; fi
if diff <(tests/build/fcond_test) tests/fcond_test.expected >/dev/null; then ok "float conditions (216 cases incl. NaN, -0.0, inf)"; else bad "float conditions"; fi
[[ "$(tests/build/proc_c_test)" == "-7 -7 0 5 13 42 1000 " ]] && ok "proc as a C callback (qsort)" || bad "proc as a C callback" "$(tests/build/proc_c_test)"

echo "== formatting and strings"
out=$(tests/build/print_test 2>&1)
if diff <(echo "$out") tests/print_test.expected >"$TMP/d"; then ok "print/sprint conversions, widths, flags"; else bad "print/sprint" "$(cat "$TMP/d")"; fi
mkdir -p "$TMP/cmp"; n=$(python3 -I tests/fmt_compare.py "$TMP/cmp")
if tools/nkbuild "$TMP/cmp/cmp.asm" >/dev/null 2>&1 && diff <("$TMP/cmp/build/cmp") "$TMP/cmp/cmp.expected" >"$TMP/d"; then ok "print matches C formatting on $n random cases"; else bad "print vs C formatting" "$(head -8 "$TMP/d")"; fi
out=$(tests/build/str_test 2>&1)
if diff <(echo "$out") tests/str_test.expected >"$TMP/d"; then ok "str.inc functions"; else bad "str.inc functions" "$(cat "$TMP/d")"; fi

echo "== debug, random, time"
out=$(tests/build/debug_test 2>&1); rc=$?
[[ "$out" == *"registers and flags preserved"* && "$out" == *"asserts passed"* && "$out" == *"assertion failed: rbx > 7"* && $rc -eq 134 ]] \
  && ok "dump_regs preserves registers/flags; assert" || bad "dump_regs/assert" "rc=$rc $out"
out=$(tests/build/random_test)
[[ "$(echo "$out" | head -2 | tr '\n' ' ')" == "be6a36374160d49b 214aaa0637a688c6 " ]] && ok "rand matches xoshiro256** reference" || bad "rand reference" "$out"
python3 -I -c "
import sys
c=[int(x) for x in sys.argv[1:7]]
sys.exit(0 if all(abs(x-100000)<2000 for x in c) else 1)" $(echo "$out" | sed -n 's/^dice: //p') && ok "rand_range is uniform (600000 dice)" || bad "rand_range uniform" "$out"
mkdir -p "$TMP/tm"; python3 -I - "$TMP/tm" <<'PY'
import random, datetime, sys
S=sys.argv[1]; lo=-62135596800   # 0001-01-01: the earliest date Python's datetime has
vals=[0,86399,86400,951782400,951868800,4107542399,4102444800,253402300799,-1,-86400,-86401,lo,-2208988800]+[random.randint(0,253402300799) for _ in range(200)]+[random.randint(lo,-1) for _ in range(100)]
lines=[f"    mov rax, {v}\n    invoke one, rax" for v in vals]
exp=[]
for v in vals:
    d=datetime.datetime(1970,1,1,tzinfo=datetime.timezone.utc)+datetime.timedelta(seconds=v)
    exp.append(d.strftime("%Y-%m-%d %H:%M:%S")+f" wd={(d.weekday()+1)%7} yd={d.timetuple().tm_yday-1}")
open(S+"/t.asm","w").write('%include "time.inc"\n%include "fmt.inc"\n%include "proc.inc"\nsection .bss\nbuf: resb 64\ntm: resb Tm_size\nsection .text\nglobal _start\nproc one, t\n    time_format buf, 64, qword [t]\n    time_split qword [t], tm\n    print "%s wd=%d yd=%d\\n", buf, qword [tm + Tm.weekday], qword [tm + Tm.yearday]\nendproc\n_start:\n'+"\n".join(lines)+"\n    sys_exit 0\n")
open(S+"/t.expected","w").write("\n".join(exp)+"\n")
PY
if tools/nkbuild "$TMP/tm/t.asm" >/dev/null 2>&1 && diff <("$TMP/tm/build/t") "$TMP/tm/t.expected" >/dev/null; then ok "time_format/time_split match Python on 313 dates (years 1 to 9999)"; else bad "time_format"; fi

check_crash() {   # KIND, EXPECTED-SIGNAL-STATUS, text that must appear...
  local kind=$1 want=$2; shift 2
  local out; out=$(tests/build/crash_test "$kind" 2>&1); local rc=$?
  local t; for t in "$@"; do [[ "$out" == *"$t"* ]] || { bad "crash report: $kind" "missing '$t' (rc=$rc)"; return; }; done
  [[ $rc -eq $want ]] && ok "crash report: $kind" || bad "crash report: $kind" "exit status $rc, wanted $want"
}
check_crash segv 139 "SIGSEGV (invalid memory access) at address 0x0" "at crash_test.asm:11 in find_item" "mov rax, [rbx]" "called from crash_test.asm:16 in lookup" "in run" "in _start"
check_crash fpe 136 "SIGFPE" "at crash_test.asm:22 in divide" "called from crash_test.asm:40 in run"
check_crash stack 139 "in forever" "the same call" "more callers not shown"
check_crash abort 134 "assertion failed: rbx should be 4" "called from crash_test.asm:47 in run"

echo "== game layer (text, sound)"
if ! have sdl2; then skp "game layer: text, sound" "no sdl2"; else
python3 -I -c "
import wave, struct, math
w = wave.open('$TMP/tone.wav', 'wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(22050)
w.writeframes(b''.join(struct.pack('<hh', int(9000*math.sin(i*2*math.pi*330/22050)), 0) for i in range(11025))); w.close()"
out=$( cd "$TMP" && SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILE="$TMP/audio.raw" "$ROOT/tests/build/game_test" 2>/dev/null )
[[ "$out" == *"width of GAME OVER at scale 6: 318"* && "$out" == *"at scale 1: 23"* ]] && ok "text_width / text_center measure correctly" || bad "text width" "$out"
[[ "$out" == *"queued ms: 450"* && "$out" == *"sound_init -> 0"* ]] && ok "sound_init and queued lengths" || bad "sound queue" "$out"
python3 -I - "$TMP/audio.raw" <<'PY' && ok "generated audio: 440 Hz tone, falling slide, fading noise" || bad "generated audio"
import struct, sys
d = open(sys.argv[1], 'rb').read()
s = struct.unpack('<%dh' % (len(d) // 2), d)[0::2]
start = next(i for i, v in enumerate(s) if v != 0)
def seg(a, b):
    x = s[start + int(a * 44.1): start + int(b * 44.1)]
    zc = sum(1 for i in range(1, len(x)) if (x[i-1] < 0) != (x[i] < 0))
    return zc / 2 / ((b - a) / 1000), max(abs(v) for v in x)
t, tp = seg(10, 90); a, _ = seg(105, 125); b, _ = seg(270, 295); n1, p1 = seg(305, 330); n2, p2 = seg(420, 445)
sys.exit(0 if 420 < t < 460 and tp == 15000 and a > b and p1 > 3 * p2 else 1)
PY
[[ -s "$TMP/game_test_text.bmp" ]] && ok "text drawn into a picture" || bad "text picture"
[[ "$out" == *"wav samples: 22050"* && "$out" == *"missing wav -> 0"* ]] && ok "sound_load converts a WAV (22050 Hz stereo -> 44100 Hz mono)" || bad "sound_load" "$out"
fi

echo "== heap and collections"
out=$(tests/build/collections_test 2>&1)
if diff <(echo "$out") tests/collections_test.expected >"$TMP/d"; then ok "heap/vec/map basics"; else bad "heap/vec/map basics" "$(cat "$TMP/d")"; fi
python3 -I -c "
s=88172645463325252; M=2**64-1; d={}
for _ in range(200000):
    s^=(s<<13)&M; s^=s>>7; s^=(s<<17)&M
    k='k%d'%(s%3000)
    if (s>>32)&3==0: d.pop(k,None)
    else: d[k]=s>>40
print('\\n'.join(sorted('%s %d'%(k,v) for k,v in d.items())))" > "$TMP/stress.expected"
if diff <(tests/build/map_stress_test | LC_ALL=C sort) "$TMP/stress.expected" >/dev/null; then ok "map matches a Python dict after 200000 random operations"; else bad "map stress"; fi
for f in double_free invalid_free; do
  tools/nkbuild tests/runtime_fail/$f.asm >/dev/null 2>&1
  out=$(tests/runtime_fail/build/$f 2>&1); rc=$?
  [[ $rc -eq 134 && "$out" == *"nasmkit: mem_free"* ]] && ok "mem_free stops on $f" || bad "mem_free $f" "rc=$rc $out"
done
rm -rf tests/runtime_fail/build

echo "== files"
head -c 400000 /dev/urandom | tr -d '\0' | head -c 300001 > "$TMP/big2"
out=$(tests/build/file_test "$TMP/f.txt" "$TMP/big2" 2>"$TMP/err")
if diff <(echo "$out") tests/file_test.expected >"$TMP/d"; then ok "read_file / write_file / next_line"; else bad "read_file / write_file / next_line" "$(cat "$TMP/d")"; fi
[[ "$(cat "$TMP/err")" == "No such file or directory" ]] && ok "read_file missing file" || bad "read_file missing file" "$(cat "$TMP/err")"
printf 'one two\n  three\tfour  five\n\nlast line no nl' > "$TMP/w.txt"
for f in "$TMP/w.txt" README.md include/syscalls.inc; do
  [[ "$($B/wc "$f")" == "$(LC_ALL=C wc "$f" | awk '{print $1, $2, $3, $4}')" ]] && ok "wc matches wc(1): $(basename "$f")" || bad "wc: $f" "$($B/wc "$f")"
done
[[ "$(cat README.md | $B/wc)" == "$(LC_ALL=C wc < README.md | awk '{print $1, $2, $3}')" ]] && ok "wc on stdin (line reader)" || bad "wc on stdin"
seq 1 200000 > "$TMP/many"
[[ "$($B/wc "$TMP/many")" == "200000 200000 1288895 $TMP/many" ]] && ok "wc across reader buffer refills" || bad "wc refills" "$($B/wc "$TMP/many")"

echo "== incremental builds"
cp examples/hello.asm "$TMP/inc.asm"
tools/nkbuild "$TMP/inc.asm" >/dev/null
tools/nkbuild "$TMP/inc.asm" | grep -q "up to date" && ok "unchanged source is skipped" || bad "unchanged source is skipped"
sleep 1.1; touch "$TMP/inc.asm"
tools/nkbuild "$TMP/inc.asm" | grep -q "up to date" && bad "edited source rebuilds" || ok "edited source rebuilds"
tools/nkbuild -f "$TMP/inc.asm" | grep -q "up to date" && bad "--force rebuilds" || ok "--force rebuilds"

mkdir -p "$TMP/ib"; printf 'blob\n' > "$TMP/ib/data.txt"
printf '%%include "syscalls.inc"\nsection .rodata\nb: incbin "data.txt"\nsection .text\nglobal _start\n_start:\n    sys_write STDOUT, b, 5\n    sys_exit 0\n' > "$TMP/ib/ib.asm"
tools/nkbuild "$TMP/ib/ib.asm" >/dev/null
(cd / && "$ROOT/tools/nkbuild" "$TMP/ib/ib.asm") | grep -q "up to date" && ok "incbin dependency: up to date from any directory" || bad "incbin dependency from another directory"
sleep 1.1; touch "$TMP/ib/data.txt"
tools/nkbuild "$TMP/ib/ib.asm" | grep -q "up to date" && bad "changed incbin file rebuilds" || ok "changed incbin file rebuilds"

echo "== projects"
tools/nknew project "$TMP/proj/demo" >/dev/null
out=$(cd / && "$ROOT/tools/nkbuild" "$TMP/proj/demo/src/greet.asm" 2>&1)   # from elsewhere, via one file
[[ "$out" == *"built: $TMP/proj/demo/build/demo"* && "$("$TMP/proj/demo/build/demo")" == *"Hello, world!"* ]] && ok "nknew project builds and runs" || bad "project build" "$out"
"$ROOT/tools/nkbuild" "$TMP/proj/demo" | grep -q "up to date" && ok "project: up to date" || bad "project: up to date"
sleep 1.1; touch "$TMP/proj/demo/src/greet.asm"
n=$("$ROOT/tools/nkbuild" "$TMP/proj/demo" | grep -c '^+ nasm')
[[ $n -eq 1 ]] && ok "project: one changed source reassembles one file" || bad "project: changed source" "reassembled $n"
sleep 1.1; touch "$TMP/proj/demo/include/greet.inc"
n=$("$ROOT/tools/nkbuild" "$TMP/proj/demo" | grep -c '^+ nasm')
[[ $n -eq 2 ]] && ok "project: changed header reassembles its users" || bad "project: changed header" "reassembled $n"
out=$("$ROOT/tools/nkbuild" --single -f "$TMP/proj/demo/src/greet.asm" 2>&1)
[[ $(echo "$out" | grep -c '^+ nasm') -eq 1 && "$out" == *"-I $TMP/proj/demo/include/"* && "$out" != *": error"* ]] \
  && ok "--single assembles one file, with the project's include dirs" || bad "--single" "$out"

check "hello" bash -c "$B/hello x | grep -q 'given 1 argument'"

echo "== regressions"
[[ "$(tests/build/cstr_scope_test)" == $'tick\ntick\ntick' ]] && ok "cstr keeps local label scope" || bad "cstr keeps local label scope"
out=$(tools/nkbuild tests/should_fail/ccallf_bare_label.asm 2>&1) && bad "ccallf rejects bare label" "it assembled" || { [[ "$out" == *"must be a literal with a decimal point"* ]] && ok "ccallf rejects bare label" || bad "ccallf rejects bare label" "$out"; }
out=$(tools/nkbuild tests/should_fail/narrow_argument.asm 2>&1) && bad "macros reject narrow arguments" "it assembled" || { [[ "$out" == *"is not 64 bits"* ]] && ok "macros reject narrow arguments" || bad "macros reject narrow arguments" "$out"; }
printf 'section .bss\nx: resq 1\nsection .text\nglobal _start\n_start:\n    mov [x], 5\n    mov qword [x], 5\n    mov eax, 60\n    xor edi, edi\n    syscall\n' > "$TMP/unsized.asm"
out=$(tools/nkbuild "$TMP/unsized.asm" 2>&1)
[[ "$out" == *"unsized.asm:6: warning: memory operand has no size"* && "$out" != *"unsized.asm:7:"* ]] && ok "nksizecheck flags unsized memory operands" || bad "nksizecheck" "$out"
out=$(tools/nkbuild tests/should_fail/rsp_argument.asm 2>&1) && bad "macros reject rsp arguments" "it assembled" || { [[ "$out" == *"uses rsp"* ]] && ok "macros reject rsp arguments" || bad "macros reject rsp arguments" "$out"; }
out=$(tools/nkbuild tests/should_fail/unsized_condition.asm 2>&1) && bad ".if rejects unsized memory" "it assembled" || { [[ "$out" == *"needs a size"* ]] && ok ".if rejects unsized memory" || bad ".if rejects unsized memory" "$out"; }
out=$(tools/nkbuild tests/should_fail/condition_spaces.asm 2>&1) && bad ".if requires spaces around operators" "it assembled" || { [[ "$out" == *"put spaces around the operator"* ]] && ok ".if requires spaces around operators" || bad ".if requires spaces around operators" "$out"; }
out=$(tools/nkbuild tests/should_fail/sizeword_argument.asm 2>&1) && bad "proc rejects an argument named byte" "it assembled" || { [[ "$out" == *"is an operand size word"* ]] && ok "proc rejects an argument named byte (it would break byte [...])" || bad "proc rejects an argument named byte" "$out"; }
rm -rf tests/should_fail/build
out=$(script -qfec "bash -c 'tests/build/rawtwice_test; stty -a'" /dev/null)
[[ "$out" == *" icanon "* && "$out" == *" echo "* ]] && ok "term_raw twice then term_restore" || bad "term_raw twice then term_restore"
out=$(script -qfec "bash -c 'tests/build/rawfail_test; echo rc=\$?; stty -a'" /dev/null | cat -v)
[[ "$out" == *'^[[?25h^[[?1049l'* && "$out" == *rc=1* && "$out" == *" icanon "* ]] && ok "fail restores terminal" || bad "fail restores terminal" "${out:0:300}"
out=$( (sleep 0.5; printf '\003') | script -qfec "bash -c 'trap : INT; $B/ansi_demo >/dev/null; echo rc=\$?; stty -a'" /dev/null)
[[ "$out" == *rc=130* && "$out" == *" icanon "* && "$out" == *" echo "* ]] && ok "Ctrl+C restores terminal, exits by SIGINT" || bad "Ctrl+C restores terminal" "${out:0:300}"
out=$(echo | tests/build/rawtwice_test 2>&1; tests/build/rawfail_test </dev/null 2>&1 >/dev/null)
[[ "$out" == *"something broke"* ]] && ok "term_raw without a tty is harmless" || bad "term_raw without a tty" "$out"

echo "== cat"
head -c 200000 /dev/urandom > "$TMP/big"; printf 'a\n' > "$TMP/a"
check "cat binary file" cmp <($B/cat "$TMP/big") "$TMP/big"
check "cat stdin" bash -c "[[ \$(printf 'xyz' | $B/cat) == xyz ]]"
out=$($B/cat "$TMP/a" "$TMP/missing" "$TMP/a" 2>&1); rc=$?
[[ "$out" == $'a\ncat: '"$TMP"$'/missing: No such file or directory\na' && $rc -eq 1 ]] && ok "cat continues after error" || bad "cat continues after error" "$out rc=$rc"

echo "== sockets"
port=$((20000 + RANDOM % 20000))
$B/echo_server $port >/dev/null & srv=$!
sleep 0.3
reply=$(exec 3<>/dev/tcp/127.0.0.1/$port; printf 'ping\n' >&3; timeout 2 head -n1 <&3)
[[ "$reply" == ping ]] && ok "echo server round trip" || bad "echo server round trip" "got '$reply'"
kill $srv 2>/dev/null; wait $srv 2>/dev/null

echo "== terminal"
out=$( (sleep 0.3; printf 'zq') | script -qfec $B/ansi_demo /dev/null | cat -v)
[[ "$out" == *'^[[93m122^[[0m'* && "$out" == *Bye.* ]] && ok "ansi raw keys" || bad "ansi raw keys" "${out: -200}"
K="$TMP/keys"; mkdir -p "$K"
if ! have ncursesw; then
  skp "ncurses demo and ncurses.inc screen checks" "no ncursesw"
elif command -v tmux >/dev/null; then
  printf 'snap\nkeys: Down Down Right\nsnap\nkeys: q\n' > "$K/demo"
  out=$(tests/tmux_screen.sh "$K/demo" "$B/curses_demo")
  [[ "$out" == *"nasmkit + ncurses: arrow keys move, q quits"* && "$(sed -n '/^----$/,$p' <<< "$out" | sed -n 9p)" == "           @" && "$out" == *"[exit 0]" ]] \
    && ok "ncurses demo: draws, moves with the arrow keys, quits" || bad "ncurses demo" "$out"
  printf 'snap\nkeys: x\n' > "$K/x"
  out=$(tests/tmux_screen.sh "$K/x" tests/build/curses_test)
  [[ "$out" == *"  screen 24 x 80"* && "$out" == *"  héllo – text ff   -42|"* && "$out" == *"key was 120"* && "$out" == *"[exit 0]" ]] \
    && ok "ncurses.inc: curses_start, mvprint (UTF-8, formats), curses_size, curses_key" || bad "ncurses.inc helpers" "$out"
  printf 'keys: c\n' > "$K/c"
  out=$(tests/tmux_screen.sh "$K/c" tests/build/curses_test)
  grep -q '^  at curses_test.asm:[0-9]* in main' <<< "$out" && grep -q '^registers:' <<< "$out" \
    && ok "ncurses: a crash report is readable (terminal given back first)" || bad "ncurses crash report" "$out"
  printf 'keys: f\n' > "$K/f"
  out=$(tests/tmux_screen.sh "$K/f" tests/build/curses_test)
  grep -q '^stopped by fail$' <<< "$out" && [[ "$out" == *"[exit 1]" ]] \
    && ok "ncurses: fail gives the terminal back" || bad "ncurses fail" "$out"
else
  ( (sleep 0.5; printf '\033[Bq') | TERM=xterm timeout 5 script -qfec $B/curses_demo /dev/null >/dev/null ) && ok "ncurses demo" || bad "ncurses demo"
  skp "ncurses screen checks" "no tmux"
fi

echo "== graphics"
if have sdl2; then
  SDL_VIDEODRIVER=dummy timeout 1 $B/sdl_demo >/dev/null 2>&1; rc=$?
  [[ $rc -eq 124 ]] && ok "sdl2 runs (dummy video)" || bad "sdl2 runs (dummy video)" "rc=$rc"
else
  skp "sdl2 runs (dummy video)" "no sdl2"
fi
if ! have gtk+-3.0; then
  skp "gtk callback" "no gtk+-3.0"
  skp "paint render" "no gtk+-3.0"
elif [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && command -v gdb >/dev/null; then
  out=$(timeout 20 gdb -q -batch -ex 'break gtk_main' -ex run -ex 'call (void)on_click(0,0)' \
        -ex 'x/s &textbuf' -ex kill $B/gtk_hello 2>&1)
  [[ "$out" == *'"Clicked 1 time(s)"'* ]] && ok "gtk callback" || bad "gtk callback" "$(echo "$out" | tail -3)"
  cat > "$TMP/paint.gdb" <<GDB
set pagination off
break gtk_main
run
set \$ev = (char*)malloc(128)
set \$w = *(void**)&area
set *(int*)(\$ev+52) = 1
set *(double*)(\$ev+24) = 10.0
set *(double*)(\$ev+32) = 10.0
call (int)on_press(\$w, \$ev, 0)
set *(double*)(\$ev+24) = 90.0
set *(double*)(\$ev+32) = 50.0
call (int)on_motion(\$w, \$ev, 0)
print *(long*)&npoints
set \$s = (void*)cairo_image_surface_create(0, 100, 60)
set \$cr = (void*)cairo_create(\$s)
call (int)on_draw(\$w, \$cr, 0)
call (int)cairo_surface_write_to_png(\$s, "$TMP/paint.png")
kill
GDB
  out=$(timeout 30 gdb -q -batch -x "$TMP/paint.gdb" $B/paint 2>&1)
  if [[ "$out" == *'= 2'* ]] && file "$TMP/paint.png" | grep -q '100 x 60'; then ok "paint: events + cairo render"; else bad "paint: events + cairo render" "$(echo "$out" | tail -3)"; fi
else
  skp "gtk callback" "no display"
  skp "paint render" "no display"
fi

echo "== applications"
for app in todo notes snake breakout view ff httpd dupes; do
  m=$(missing_lib "apps/$app"); [[ -z "$m" ]] || { skp "apps/$app (builds and its checks)" "no $m"; continue; }
  out=$(tools/nkbuild "apps/$app" 2>&1) && ok "apps/$app builds" || bad "apps/$app builds" "$(echo "$out" | tail -5)"
done
T2="$TMP/todo.txt"
apps/todo/build/todo -a "buy milk" "$T2" && apps/todo/build/todo -a "write the docs" "$T2" && apps/todo/build/todo -a "fix the bike" "$T2"
[[ "$(apps/todo/build/todo -l "$T2")" == $'  1 [ ] buy milk\n  2 [ ] write the docs\n  3 [ ] fix the bike' ]] && ok "todo -a / -l" || bad "todo -a / -l" "$(apps/todo/build/todo -l "$T2")"
( sleep 0.4; printf '\033[B'; sleep 0.1; printf ' '; sleep 0.1; printf 'a'; sleep 0.1; printf 'call mom\n'; sleep 0.1
  printf 'KK'; sleep 0.1; printf '\033[H'; sleep 0.1; printf 'd'; sleep 0.2; printf 'q'; sleep 0.3 ) |
  script -qfec "stty rows 12 cols 60; apps/todo/build/todo $T2" /dev/null >/dev/null
[[ "$(cat "$T2")" == $'[ ] call mom\n[x] write the docs\n[ ] fix the bike' ]] && ok "todo full-screen: move, toggle, add, reorder, delete" || bad "todo full-screen" "$(cat "$T2")"
if ! have gtk+-3.0; then
  :   # skipped above
elif [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
  printf 'first line\n' > "$TMP/n_in.txt"
  cat > "$TMP/n.gdb" <<GDB
set pagination off
break gtk_main
run $TMP/n_in.txt
call (void)gtk_text_buffer_insert_at_cursor(*(void**)&buffer, "typed\\n", -1)
printf "T1 %s\\n", (char*)gtk_window_get_title(*(void**)&window)
printf "SAVE %ld\\n", ((long(*)(char*))doc_save)("$TMP/n_out.txt")
printf "T2 %s\\n", (char*)gtk_window_get_title(*(void**)&window)
kill
GDB
  out=$(timeout 60 gdb -q -batch -x "$TMP/n.gdb" apps/notes/build/notes 2>&1)
  [[ "$out" == *"T1 n_in.txt * - notes"* && "$out" == *"SAVE 0"* && "$out" == *"T2 n_out.txt - notes"* && "$(cat "$TMP/n_out.txt" 2>/dev/null)" == *typed* ]] \
    && ok "notes: load, edit (title *), save" || bad "notes" "$(echo "$out" | grep -E '^(T1|T2|SAVE)')"
else
  skp "notes" "no display"
fi

if have sdl2; then
fails=0
for seed in 1 2 3 7 42 1000 12345 99999; do
  [[ "$(apps/snake/build/snake --test $seed 3000)" == "$(python3 -I tests/snake_model.py $seed 3000)" ]] || fails=$((fails+1))
done
[[ $fails -eq 0 ]] && ok "snake rules match an independent model (8 seeds)" || bad "snake vs model" "$fails seeds differ"
out=$(apps/snake/build/snake --shot "$TMP/snake.bmp" 7 400 2>&1)
python3 -I -c "
import struct,sys
d=open(sys.argv[1],'rb').read()
w,h=struct.unpack('<ii',d[18:26]); sys.exit(0 if d[:2]==b'BM' and (w,abs(h))==(768,576) else 1)" "$TMP/snake.bmp" 2>/dev/null \
  && ok "snake draws a frame without a window (768x576 BMP)" || bad "snake --shot" "$out"
SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy HOME="$TMP" timeout 1 apps/snake/build/snake >/dev/null 2>&1; rc=$?
[[ $rc -eq 124 ]] && ok "snake game loop runs (dummy video)" || bad "snake game loop" "rc=$rc"

fails=0
for seed in 1 2 3; do apps/breakout/build/breakout --check $seed 100000 >/dev/null 2>&1 || fails=$((fails+1)); done
[[ $fails -eq 0 ]] && ok "breakout physics checked every step (3 x 100000 steps)" || bad "breakout physics" "$fails seeds failed"
[[ "$(apps/breakout/build/breakout --idle 1 100000)" == *"lives 0"* ]] && ok "breakout: lives run out, game over" || bad "breakout idle"
apps/breakout/build/breakout --shot "$TMP/bo.bmp" 4 2500 >/dev/null 2>&1
python3 -I -c "
import struct,sys
d=open(sys.argv[1],'rb').read(); w,h=struct.unpack('<ii',d[18:26]); sys.exit(0 if d[:2]==b'BM' and (w,abs(h))==(800,600) else 1)" "$TMP/bo.bmp" 2>/dev/null \
  && ok "breakout draws a frame without a window" || bad "breakout --shot"
SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout 1 apps/breakout/build/breakout >/dev/null 2>&1; [[ $? -eq 124 ]] && ok "breakout game loop runs (dummy video)" || bad "breakout game loop"
for g in snake breakout; do
  apps/$g/build/$g --title-shot "$TMP/$g-title.bmp" >/dev/null 2>&1 && [[ -s "$TMP/$g-title.bmp" ]] && ok "$g title screen draws" || bad "$g title screen"
done
fi

echo "== install"
make -s install PREFIX="$TMP/prefix" >/dev/null 2>&1
mkdir -p "$TMP/elsewhere"
( cd "$TMP/elsewhere" && "$TMP/prefix/bin/nknew" structured hi >/dev/null && "$TMP/prefix/bin/nkbuild" hi.asm >/dev/null 2>&1 ) \
  && [[ "$("$TMP/elsewhere/build/hi")" == *"5 4 3 2 1"* ]] && ok "make install: installed nknew/nkbuild work anywhere" || bad "make install"
grep -q "prefix/share/nasmkit/include" <("$TMP/prefix/bin/nkbuild" -f "$TMP/elsewhere/hi.asm" 2>&1) && ok "installed nkbuild uses the installed headers" || bad "installed nkbuild headers"
printf 'a needle here\n' > "$TMP/elsewhere/n.txt"
[[ "$("$TMP/prefix/bin/seek" needle "$TMP/elsewhere/n.txt")" == "1:a needle here" && -x "$TMP/prefix/bin/ff" && -x "$TMP/prefix/bin/dupes" && ( -n "$(have ncursesw || echo no)" || -x "$TMP/prefix/bin/nkview" ) && -x "$TMP/prefix/bin/nk" ]] \
  && ok "make install: the programs seek, ff, dupes, nkview and the nk command are installed" || bad "make install: programs"
printf 'section .data\nx: dd 1\nsection .text\nglobal _start\n_start:\n    mov rax, [x]\n' > "$TMP/elsewhere/sz.asm"
out=$("$TMP/prefix/bin/nklint" "$TMP/elsewhere/sz.asm" 2>&1)
[[ "$out" == *"reads 8 bytes at x, which has 4"* ]] && ok "make install: the installed nklint finds the kit through its link" || bad "installed nklint" "$out"
make -s uninstall PREFIX="$TMP/prefix" >/dev/null && [[ ! -e "$TMP/prefix/bin/nkbuild" && ! -e "$TMP/prefix/bin/seek" ]] && ok "make uninstall" || bad "make uninstall"
tools/nkcheck >/dev/null && ok "nkcheck: requirements present" || bad "nkcheck"

echo "== course programs"
n_ok=0; n_bad=0; n_skip=0; skip_why=""
for src in course/*/*.asm; do
  [[ -e "$src" ]] || continue
  base="${src%.asm}"; name="${base#course/}"
  m=$(missing_lib "$src"); [[ -z "$m" ]] || { n_skip=$((n_skip+1)); [[ " $skip_why " == *" $m "* ]] || skip_why="$skip_why $m"; continue; }
  if ! out=$(tools/nkbuild "$src" 2>&1); then
    bad "course: $name builds" "$(echo "$out" | grep -E 'error|fatal' | head -3)"; n_bad=$((n_bad+1)); continue
  fi
  if [[ -f "$base.keys" && -f "$base.screen" ]]; then
    # a full-screen program: keys sent through tmux, the screen compared
    bin="$ROOT/$(dirname "$src")/build/$(basename "$base")"
    if ! command -v tmux >/dev/null; then n_ok=$((n_ok+1)); continue; fi
    got=$(cd "$(dirname "$src")" && "$ROOT/tests/tmux_screen.sh" "$ROOT/$base.keys" "$bin")
    if [[ "$got" == "$(cat "$base.screen")" ]]; then n_ok=$((n_ok+1)); else
      bad "course: $name screen" "$(diff <(echo "$got") "$base.screen" | head -8)"; n_bad=$((n_bad+1)); fi
  elif [[ -f "$base.expected" ]]; then
    bin="$ROOT/$(dirname "$src")/build/$(basename "$base")"
    args=(); [[ -f "$base.args" ]] && read -r -a args < "$base.args"
    if [[ -f "$base.stdin" ]]; then got=$( (cd "$(dirname "$src")" && timeout 10 "$bin" "${args[@]}" < "$ROOT/$base.stdin") 2>&1 )
    else got=$( (cd "$(dirname "$src")" && timeout 10 "$bin" "${args[@]}" < /dev/null) 2>&1 ); fi
    if [[ "$got" == "$(cat "$base.expected")" ]]; then n_ok=$((n_ok+1)); else
      bad "course: $name output" "$(diff <(echo "$got") "$base.expected" | head -6)"; n_bad=$((n_bad+1)); fi
  else
    n_ok=$((n_ok+1))
  fi
done
(( n_ok + n_bad > 0 )) && { (( n_bad == 0 )) && ok "course: all $n_ok programs build and print what they should" || true; }
(( n_skip == 0 )) || skp "course: $n_skip programs" "no${skip_why}"

echo "== Lite XL plugin"
LXAPP=$(ls "$HOME"/bin/LiteXL*.AppImage 2>/dev/null | head -1)
# the AppImage is unpacked (--appimage-extract: no FUSE needed) and run headless
[[ -n "$LXAPP" ]] && mkdir -p "$TMP/lx/user/plugins" && (cd "$TMP/lx" && "$LXAPP" --appimage-extract >/dev/null 2>&1)
if [[ -z "$LXAPP" ]]; then
  skp "Lite XL plugin" "no ~/bin/LiteXL*.AppImage"
elif ! command -v luac5.4 >/dev/null; then
  skp "Lite XL plugin" "no luac5.4 (Debian: lua5.4)"
elif [[ ! -x "$TMP/lx/squashfs-root/usr/bin/lite-xl" ]]; then
  skp "Lite XL plugin" "$LXAPP --appimage-extract did not give squashfs-root/usr/bin/lite-xl"
else
  luac5.4 -p editor/lite-xl/nasmkit.lua $(ls editor/lite-xl/nasmkit/*.lua 2>/dev/null) && ok "plugin: Lua syntax (the plugin and its feature files)" || bad "plugin: Lua syntax"
  ln -s "$ROOT/editor/lite-xl/nasmkit.lua" "$TMP/lx/user/plugins/nasmkit.lua"
  cp tests/lite-xl/plugin_test.lua "$TMP/lx/user/plugins/zz_test.lua"
  ( cd "$TMP/lx" && NASMKIT_HOME="$ROOT" SDL_VIDEODRIVER=dummy LITE_USERDIR="$TMP/lx/user" NK_ROOT="$ROOT" NK_TEST_RESULT="$TMP/lx/result" \
      timeout -s KILL 60 "$TMP/lx/squashfs-root/usr/bin/lite-xl" >/dev/null 2>&1 )
  # a theme chosen in init.lua must win over the plugin's default
  mkdir -p "$TMP/lx/user2/plugins"
  ln -s "$ROOT/editor/lite-xl/nasmkit.lua" "$TMP/lx/user2/plugins/nasmkit.lua"
  cp tests/lite-xl/plugin_test.lua "$TMP/lx/user2/plugins/zz_test.lua"
  echo 'local core = require "core"; core.reload_module("colors.summer")' > "$TMP/lx/user2/init.lua"
  ( cd "$TMP/lx" && NASMKIT_HOME="$ROOT" SDL_VIDEODRIVER=dummy LITE_USERDIR="$TMP/lx/user2" NK_ROOT="$ROOT" NK_TEST_RESULT="$TMP/lx/result2" NK_EXPECT_THEME=user \
      timeout -s KILL 60 "$TMP/lx/squashfs-root/usr/bin/lite-xl" >/dev/null 2>&1 )
  grep -q "^theme ok" "$TMP/lx/result2" 2>/dev/null && ok "plugin: a theme set in init.lua is kept" || bad "plugin: user theme kept" "$(cat "$TMP/lx/result2" 2>/dev/null)"
  if [[ -s "$TMP/lx/result" ]]; then
    while read -r name verdict detail; do
      [[ "$verdict" == ok ]] && ok "plugin: $name" || bad "plugin: $name" "$detail"
    done < "$TMP/lx/result"
  else
    bad "plugin: headless Lite XL run" "no results"
  fi
  # every other tests/lite-xl/NAME_test.lua: its own headless Lite XL
  for t in tests/lite-xl/*_test.lua; do
    n=$(basename "$t" _test.lua)
    [[ "$n" == plugin ]] && continue
    u="$TMP/lx/u_$n"; mkdir -p "$u/plugins"
    ln -s "$ROOT/editor/lite-xl/nasmkit.lua" "$u/plugins/nasmkit.lua"
    cp "$t" "$u/plugins/zz_test.lua"
    ( cd "$TMP/lx" && NASMKIT_HOME="$ROOT" SDL_VIDEODRIVER=dummy LITE_USERDIR="$u" NK_ROOT="$ROOT" NK_TMP="$TMP/lx/t_$n" NK_TEST_RESULT="$TMP/lx/result_$n" \
        timeout -s KILL 90 "$TMP/lx/squashfs-root/usr/bin/lite-xl" >/dev/null 2>&1 )
    if [[ -s "$TMP/lx/result_$n" ]]; then
      while read -r name verdict detail; do
        [[ "$verdict" == ok ]] && ok "plugin $n: $name" || bad "plugin $n: $name" "$detail"
      done < "$TMP/lx/result_$n"
    else
      bad "plugin $n: headless Lite XL run" "no results"
    fi
  done
fi

out=$(tools/nkaddr examples/build/hello hello.asm:15 2>&1); [[ "$out" =~ ^0x[0-9a-f]+\ \ hello.asm:15\ \ _start ]] && ok "nkaddr: source line to address (for edb)" || bad "nkaddr" "$out"
echo "== view (ncurses app)"
if ! have ncursesw; then
  skp "view" "no ncursesw"
elif command -v tmux >/dev/null; then
  if out=$(tools/nkbuild apps/view 2>&1); then ok "view builds (ncurses found through its own include file)"; else bad "view builds" "$out"; fi
  V=apps/view/build/view; VT="$TMP/view.txt"
  python3 -I -c '
for i in range(1, 101):
    print({3: "tab\there", 5: "utf-8: héllo wörld", 57: "line 57 has the needle in it, needle twice"}.get(i, f"line {i}"))' > "$VT"
  printf 'snap\nkeys: Space\nsnap\ntext: /needle\nkeys: Enter\nattr\nkeys: G\nsnap\nkeys: g l\nsnap\nresize: 60x10\nwait: 0.4\nsnap\nkeys: q\n' > "$K/view"
  out=$(tests/tmux_screen.sh "$K/view" "$V" "$VT")
  python3 -I - "$out" <<'PY' && ok "view: pages, search with highlight, end, line numbers, resize, quit" || bad "view session" "$out"
import sys
s = sys.argv[1].split("----\n")
def lines(i): return s[i].rstrip("\n").split("\n")
first, page2, found, end, nums, small, rest = s
assert lines(0)[2] == "tab     here" and lines(0)[4] == "utf-8: héllo wörld", "first screen"
assert lines(0)[23] == " view.txt  lines 1-23 of 100  23%", lines(0)[23]
assert lines(1)[0] == "line 24" and "lines 24-46 of 100" in lines(1)[23], "page 2"
assert found.startswith("line 57 has the \x1b[1m\x1b[30m\x1b[43mneedle\x1b[0m in it"), "highlight"
assert lines(3)[22] == "line 100" and "lines 78-100 of 100  100%" in lines(3)[23], "end"
assert lines(4)[0] == "     1 line 1" and lines(4)[2] == "     3 tab     here", "numbers"
assert len(lines(5)) == 10 and "lines 1-9 of 100" in lines(5)[9], "resize"
assert rest.strip() == "[exit 0]", rest
PY
  printf '日本語のテキスト\tafter tab\n1234567😀z\ne\xcc\x81 combining\nbad \xff\xfe bytes\n' > "$TMP/wide.txt"
  printf 'snap\nkeys: Right\nsnap\nkeys: q\n' > "$K/wide"
  out=$(tests/tmux_screen.sh "$K/wide" "$V" "$TMP/wide.txt")
  [[ "$out" == *$'日本語のテキスト        after tab\n1234567😀z\ne\xcc\x81 combining\nbad ?? bytes'* && "$out" == *$'----\nテキスト        after tab\n z\n'* ]] \
    && ok "view: wide characters, emoji, combining accents, broken bytes, cut at the edge" || bad "view wide characters" "$out"
  out=$("$V" /nonexistent 2>&1); [[ $? -eq 1 && "$out" == "view: /nonexistent: No such file or directory" ]] && ok "view: a missing file is reported" || bad "view missing file" "$out"
  : > "$TMP/empty.txt"; printf 'a\r\nb\r\nlast' > "$TMP/crlf.txt"
  printf 'keys: G\nsnap\nkeys: q\n' > "$K/end"
  out=$(tests/tmux_screen.sh "$K/end" "$V" "$TMP/empty.txt")$(tests/tmux_screen.sh "$K/end" "$V" "$TMP/crlf.txt")
  [[ "$out" == *" empty.txt  (empty)"* && "$out" == *$'a\nb\nlast'* && "$out" == *"lines 1-3 of 3  100%"* ]] \
    && ok "view: empty file, CRLF line ends, no final newline" || bad "view edge cases" "$out"
else
  skp "view" "no tmux"
fi

echo "== more syscalls"
diff <(tests/build/syscalls2_test 2>&1) tests/syscalls2_test.expected >/dev/null && ok "syscalls: 30 more macros (epoll, waitid, pread, mprotect, getrandom ...)" || bad "syscalls2" "$(diff <(tests/build/syscalls2_test 2>&1) tests/syscalls2_test.expected | head -5)"

echo "== UTF-8"
tests/build/utf8_test widths > "$TMP/widths.bin"
python3 -I - "$ROOT" "$TMP/widths.bin" <<'PY' && ok "char_width: all 1114112 code points match Python's Unicode data" || bad "char_width"
import sys, importlib.util
spec = importlib.util.spec_from_file_location("mk", sys.argv[1] + "/tools/mkwidths.py")
mk = importlib.util.module_from_spec(spec); spec.loader.exec_module(mk)
d = open(sys.argv[2], "rb").read()
sys.exit(len(d) != 0x110000 or any(d[cp] != mk.width(cp) for cp in range(0x110000)))
PY
n=0; for seed in 1 2 3; do python3 -I tests/utf8_model.py $seed "$TMP/u.bin" > "$TMP/u.exp" && tests/build/utf8_test decode < "$TMP/u.bin" | cmp -s - "$TMP/u.exp" && n=$((n+1)); done
[[ $n -eq 3 ]] && ok "utf8_decode: valid, overlong, surrogate and cut-off sequences match a model" || bad "utf8_decode" "$n of 3 seeds"

echo "== static linking"
mkdir -p "$TMP/st" && cp examples/curses_demo.asm "$TMP/st/" && tools/nknew libc "$TMP/st/cprog" >/dev/null
out=$(tools/nkbuild --static "$TMP/st/cprog.asm" 2>&1) && file "$TMP/st/build/cprog" | grep -q "statically linked" && [[ "$("$TMP/st/build/cprog")" == "Hello from cprog"* ]] \
  && ok "--static: a libc program has no library dependencies" || bad "--static libc" "$out"
out=$(tools/nkbuild "$TMP/st/cprog.asm" 2>&1); file "$TMP/st/build/cprog" | grep -q "dynamically linked" && ok "--static: dropping the flag relinks dynamically" || bad "static -> dynamic relink" "$out"
if ! have ncursesw; then skp "--static: an ncurses program links and runs" "no ncursesw"; else
out=$(tools/nkbuild --static "$TMP/st/curses_demo.asm" 2>&1) && file "$TMP/st/build/curses_demo" | grep -q "statically linked" \
  && ( (sleep 0.5; printf '\033[Bq') | TERM=xterm timeout 5 script -qfec "$TMP/st/build/curses_demo" /dev/null >/dev/null ) \
  && ok "--static: an ncurses program links and runs" || bad "--static ncurses" "$out"
fi
out=$(tools/nkbuild --static examples/sdl_demo.asm 2>&1); rc=$?
[[ $rc -eq 2 && "$out" == *"cannot be linked statically"* ]] && ok "--static: SDL2 refused with an explanation" || bad "--static sdl2" "rc=$rc $out"

echo "== audit"
A="$ROOT/tests/audit"
for f in abi_test heap_stress regress readline_fuzz bad_heap bad_heap2 bad_heap3 bad_small bad_rbp; do
  [[ -z "$(missing_lib "$A/$f.asm")" ]] || continue
  out=$(tools/nkbuild -f "$A/$f.asm" 2>&1) || bad "audit: $f builds" "$out"
done
m=$(missing_lib "$A/abi_test.asm")
if [[ -n "$m" ]]; then skp "ABI: library routines keep rbx rbp r12-r15 rsp and DF" "no $m"; else
out=$(SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy "$A/build/abi_test" < /dev/null 2>&1 >/dev/null)
[[ "$out" == *"0 failure(s)"* ]] && ok "ABI: library routines keep rbx rbp r12-r15 rsp and DF" || bad "ABI checker" "$out"
fi
check "heap stress: 200000 random operations, contents verified" "$A/build/heap_stress"
check "audit regressions (proc names, map churn, sizes, dates, read_line)" bash -c "echo x | '$A/build/regress'"
python3 -I "$A/readline_model.py" 7 "$TMP/rl" && cmp -s <("$A/build/readline_fuzz" < "$TMP/rl.in") "$TMP/rl.expected" \
  && ok "read_line matches a model on long and odd lines" || bad "read_line model"
out=$("$A/build/bad_heap" 2>&1); [[ "$out" == *"block already freed (double free)"* ]] && ok "freeing a big block twice is reported" || bad "big double free" "$out"
out=$("$A/build/bad_heap2" 2>&1); [[ "$out" == *"double free"* && "$out" != *"reused"* ]] && ok "freeing a big block after its address could be reused is reported" || bad "big double free after reuse" "$out"
out=$("$A/build/bad_heap3" late 2>&1); [[ "$out" == *"block already freed (double free)"* ]] && ok "a double free after 20000 other big blocks is still reported" || bad "late double free" "$out"
out=$("$A/build/bad_heap3" use 2>&1); [[ "$out" == *"SIGSEGV"*"at bad_heap3.asm:"* ]] && ok "writing to a freed big block crashes at that line" || bad "use after free" "$out"
out=$("$A/build/bad_heap3" over 2>&1); [[ "$out" == *"SIGSEGV"*"at bad_heap3.asm:"* ]] && ok "writing past a big block hits its guard page" || bad "overrun" "$out"
out=$("$A/build/bad_heap3" maps 2>&1); [[ "$out" =~ ^[0-9]+$ && $out -lt 100 ]] && ok "big-block churn keeps the mapping count small ($out)" || bad "mapping count" "$out"
out=$(ulimit -v 400000; "$A/build/heap_stress" 2>&1); [[ "$out" == *", 0 errors" ]] && ok "heap works without spare address space (ulimit -v)" || bad "heap under ulimit -v" "$out"
out=$("$A/build/bad_small" reuse 2>&1); [[ "$out" == *"block already freed (double free)"* && "$out" != *"handed out again"* ]] && ok "small blocks: a double free after 1000 same-size allocations is reported" || bad "small double free" "$out"
out=$("$A/build/bad_small" written 2>&1); [[ "$out" == *"written after mem_free"* ]] && ok "small blocks: a write after free is reported when the block leaves the holding area" || bad "small write after free" "$out"
out=$("$A/build/bad_small" ok 2>&1); [[ "$out" == "ok" ]] && ok "small blocks: a normal workload passes silently" || bad "small blocks ok" "$out"
out=$(NK_HEAP_DEBUG=1 "$A/build/bad_small" written 2>&1); [[ "$out" == *"SIGSEGV"*"at bad_small.asm:"*" in _start"* ]] && ok "NK_HEAP_DEBUG=1: a write after free crashes at that line" || bad "debug write after free" "$out"
out=$(NK_HEAP_DEBUG=1 "$A/build/bad_small" over 2>&1); [[ "$out" == *"SIGSEGV"*"at bad_small.asm:"* ]] && ok "NK_HEAP_DEBUG=1: a write past a small block crashes at that line" || bad "debug overrun" "$out"
out=$(NK_HEAP_DEBUG=1 "$A/build/bad_small" reuse 2>&1); [[ "$out" == *"double free"* ]] && ok "NK_HEAP_DEBUG=1: double free reported" || bad "debug double free" "$out"
out=$(NK_HEAP_DEBUG=1 "$A/build/heap_stress" 2>&1); [[ "$out" == *"NK_HEAP_DEBUG=1"*", 0 errors" ]] && ok "NK_HEAP_DEBUG=1: heap stress passes (and the mode is announced)" || bad "debug heap stress" "$out"
out=$(echo x | NK_HEAP_DEBUG=1 "$A/build/regress" 2>&1 | grep -v '^ok' | grep -v 'NK_HEAP_DEBUG=1: every block'); [[ -z "$out" ]] && ok "NK_HEAP_DEBUG=1: the regression checks (map, vec, sizes) pass" || bad "debug regress" "$out"
out=$("$A/build/bad_rbp" 2>&1); [[ "$out" == *"at bad_rbp.asm:12"* ]] && ok "crash report survives a garbage rbp" || bad "crash with garbage rbp" "$out"
out=$(tools/nkbuild tests/should_fail/elseif_after_else.asm 2>&1) && bad ".elseif after .else rejected" "it assembled" || { [[ "$out" == *".elseif after .else"* ]] && ok ".elseif after .else rejected" || bad ".elseif after .else" "$out"; }
out=$(tools/nkbuild tests/should_fail/big_equ.asm 2>&1) && bad "too-large equ constant rejected" "it assembled" || { [[ "$out" == *"exceeds bounds"* ]] && ok "too-large equ constant rejected" || bad "too-large equ constant" "$out"; }
printf '%%include "term_ansi.inc"\nsection .bss\ncolor: resq 1\nsection .text\nglobal _start\n_start:\n    mov [color], BLUE\n' > "$TMP/blue.asm"
out=$(tools/nksizecheck "$TMP/blue.asm" 2>&1); [[ "$out" == *"no size"* ]] && ok "nksizecheck: constants named like registers (BLUE)" || bad "nksizecheck BLUE" "$out"
mkdir -p "$TMP/sp ace" && cp examples/hello.asm "$TMP/sp ace/h i.asm" && tools/nkbuild "$TMP/sp ace/h i.asm" >/dev/null 2>&1
out=$(tools/nkbuild "$TMP/sp ace/h i.asm" 2>&1); [[ "$out" == *"up to date"* ]] && ok "incremental build in a path with spaces" || bad "path with spaces" "$out"

# more groups: every tests/checks/NAME.sh is sourced here; it can use ok,
# bad, skp, check, $ROOT, $TMP and the programs built above
for c in tests/checks/*.sh; do
  [[ -e "$c" ]] || continue
  # shellcheck disable=SC1090
  source "$c"
done

echo "== random inputs and the docs programs (tests/audit/run.sh)"
while IFS= read -r line; do
  case "$line" in
    "  PASS  "*) ok "${line#  PASS  }" ;;
    "  FAIL  "*) last="${line#  FAIL  }"; bad "$last" ;;
    "        "*) echo "$line" ;;
  esac
done < <(tests/audit/run.sh 2>&1)

echo "== documentation"
if out=$(tools/doccheck 2>&1); then ok "docs: every macro has a note, links resolve"; else bad "docs (tools/doccheck)" "$(echo "$out" | head -20)"; fi

echo
echo "$pass passed, $failn failed, $skip skipped"
[[ $failn -eq 0 ]]
