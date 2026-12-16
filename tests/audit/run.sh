#!/usr/bin/env bash
# tests/audit/run.sh - random-input checks and the docs programs, run in
# parallel (part of make test; also alone as make audit):
#   argument placement fuzz (ccall, syscall loader, print)  - 5 seeds
#   parse_* / str_* / next_token against Python             - 5 seeds
#   read_line against a model, from files and chunked pipes  - 25 seeds
#   every complete program in docs/ builds (or fails where the note says)
# Prints PASS/FAIL lines like tests/run.sh; exit status 1 if any failed.
set -u
A="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$A/../.." && pwd)"; cd "$ROOT"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
make -s lib

argfuzz() {     # argfuzz SEED -> "ok" or a reason
  local d="$TMP/arg$1"; mkdir -p "$d"
  python3 -I "$A/gen_argfuzz.py" "$d" "$1" >/dev/null
  tools/nkbuild -f "$d/argfuzz.asm" >/dev/null 2>&1 || { echo "does not build"; return; }
  local out; out=$("$d/build/argfuzz") || { echo "register mismatch"; return; }
  python3 -I -c '
import sys; g=sys.argv[1].split("\n"); e=open(sys.argv[2]).read().rstrip("\n").split("\n")
sys.exit(len(g)!=len(e) or any(len(a.split())!=len(b.split()) or any(y!="ADDR" and x!=y for x,y in zip(a.split(),b.split())) for a,b in zip(g,e)))' \
    "$(grep '^T' <<< "$out")" "$d/argfuzz.expected" && echo ok || echo "print output differs"
}
strfuzz() {
  local d="$TMP/str$1"; mkdir -p "$d"
  python3 -I "$A/gen_strfuzz.py" "$d" "$1"
  tools/nkbuild -f "$d/strfuzz.asm" >/dev/null 2>&1 || { echo "does not build"; return; }
  diff <("$d/build/strfuzz") "$d/strfuzz.expected" >/dev/null && echo ok || echo "differs from Python"
}
readline() {
  local d="$TMP/rl$1"; mkdir -p "$d"
  python3 -I "$A/readline_model.py" "$1" "$d/c"
  cmp -s <("$A/build/readline_fuzz" < "$d/c.in") "$d/c.expected" || { echo "differs (file)"; return; }
  python3 -I -c '
import os, random, sys
d = open(sys.argv[1], "rb").read(); r = random.Random(int(sys.argv[2])); i = 0
while i < len(d):
    n = r.choice([1, 2, 3, 7, 100, 4096, 70000]); os.write(1, d[i:i+n]); i += n' "$d/c.in" "$1" \
    | "$A/build/readline_fuzz" | cmp -s - "$d/c.expected" && echo ok || echo "differs (pipe)"
}

tools/nkbuild -f "$A/readline_fuzz.asm" >/dev/null 2>&1
for s in 1 2 3 4 5; do argfuzz $s > "$TMP/r.arg$s" & strfuzz $s > "$TMP/r.str$s" & done
for s in $(seq 1 25); do readline $s > "$TMP/r.rl$s" & done
python3 -I "$A/doc_programs.py" "$TMP/docs" > "$TMP/r.docs" 2>&1; echo $? > "$TMP/r.docs.rc"
wait

fail=0
say() { if [[ $1 == ok ]]; then echo "  PASS  $2"; else echo "  FAIL  $2"; [[ -n "${3:-}" ]] && sed 's/^/        /' <<< "$3"; fail=$((fail+1)); fi; }
summary() {     # summary PREFIX COUNT TEXT
  local bad=() s r
  for s in $(seq 1 "$2"); do r=$(cat "$TMP/r.$1$s"); [[ "$r" == ok ]] || bad+=("seed $s: $r"); done
  (( ${#bad[@]} == 0 )) && say ok "$3" || say no "$3" "$(printf '%s\n' "${bad[@]}")"
}
summary arg 5 "argument placement: 5 random programs (ccall, syscall loader, print get every argument right)"
summary str 5 "strings and parsers: 1250 random cases match Python"
summary rl 25 "read_line: 25 random inputs match a model, from a file and from a pipe in random chunks"
[[ $(cat "$TMP/r.docs.rc") == 0 ]] && say ok "$(head -1 "$TMP/r.docs")" || say no "docs programs" "$(cat "$TMP/r.docs")"
exit $(( fail > 0 ))
