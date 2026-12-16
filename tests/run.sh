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

echo "== build"
if out=$(make -s all 2>&1 && for t in tests/*_test.asm; do tools/nkbuild "$t" || exit 1; done 2>&1); then ok "make + nkbuild"; else bad "build" "$out"; echo "$failn failed"; exit 1; fi

echo "== templates"
for t in templates/*.asm; do
  n=$(basename "$t" .asm)
  if tools/nknew "$n" "$TMP/tpl/t_$n.asm" >/dev/null && out=$(tools/nkbuild "$TMP/tpl/t_$n.asm" 2>&1); then ok "template $n builds"; else bad "template $n builds" "$out"; fi
done
[[ "$("$TMP/tpl/build/t_plain")" == "Hello from t_plain" ]] && ok "template name substitution" || bad "template name substitution"

echo "== io / syscalls"
out=$(tests/build/fmt_test 2>"$TMP/err"); rc=$?
if diff <(echo "$out") tests/fmt_test.expected >"$TMP/d"; then ok "number/string formatting"; else bad "number/string formatting" "$(cat "$TMP/d")"; fi
err=$(cat "$TMP/err")
[[ "$err" == $'No such file or directory\nclose: Bad file descriptor (errno 9)' ]] && ok "errno messages" || bad "errno messages" "$err"
[[ $rc -eq 1 ]] && ok "or_die exit status" || bad "or_die exit status" "rc=$rc"

out=$(tests/build/ccallf_test 2>&1)
[[ "$out" == "$(cat tests/ccallf_test.expected)" ]] && ok "ccallf double arguments" || bad "ccallf double arguments" "$out"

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

check "hello" bash -c "$B/hello x | grep -q 'given 1 argument'"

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
( (sleep 0.5; printf '\033[Bq') | TERM=xterm timeout 5 script -qfec $B/curses_demo /dev/null >/dev/null ) && ok "ncurses demo" || bad "ncurses demo"

echo "== graphics"
SDL_VIDEODRIVER=dummy timeout 1 $B/sdl_demo >/dev/null 2>&1; rc=$?
[[ $rc -eq 124 ]] && ok "sdl2 runs (dummy video)" || bad "sdl2 runs (dummy video)" "rc=$rc"
if [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && command -v gdb >/dev/null; then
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

echo
echo "$pass passed, $failn failed, $skip skipped"
[[ $failn -eq 0 ]]
