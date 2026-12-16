#!/usr/bin/env bash
# tests/audit/run.sh - slower audit checks (make audit):
#   argument placement fuzz (ccall, syscall loader, print)  - 5 seeds
#   parse_* / str_* / next_token against Python             - 5 seeds
#   read_line against a model, from files and chunked pipes  - 25 seeds
#   every complete program in docs/ builds (or fails where the note says)
set -u
A="$(cd "$(dirname "$0")" && pwd)"; ROOT="$(cd "$A/../.." && pwd)"; cd "$ROOT"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
fail=0
say() { printf '  %-5s %s\n' "$1" "$2"; [[ $1 == FAIL ]] && fail=$((fail+1)); return 0; }

echo "== argument placement"
for seed in 1 2 3 4 5; do
  python3 -I "$A/gen_argfuzz.py" "$TMP" $seed >/dev/null
  tools/nkbuild -f "$TMP/argfuzz.asm" >/dev/null 2>&1 || { say FAIL "argfuzz seed $seed does not build"; continue; }
  out=$("$TMP/build/argfuzz") || { say FAIL "argfuzz seed $seed: register mismatch"; continue; }
  got=$(grep '^T' <<< "$out"); exp=$(cat "$TMP/argfuzz.expected")
  python3 -I -c '
import sys; g=sys.argv[1].split("\n"); e=sys.argv[2].split("\n")
sys.exit(len(g)!=len(e) or any(len(a.split())!=len(b.split()) or any(y!="ADDR" and x!=y for x,y in zip(a.split(),b.split())) for a,b in zip(g,e)))' "$got" "$exp" \
    && say ok "seed $seed: ccall, syscall loader and print get every argument right" || say FAIL "argfuzz seed $seed: print output differs"
done

echo "== strings and parsers"
for seed in 1 2 3 4 5; do
  python3 -I "$A/gen_strfuzz.py" "$TMP" $seed
  tools/nkbuild -f "$TMP/strfuzz.asm" >/dev/null 2>&1 || { say FAIL "strfuzz seed $seed does not build"; continue; }
  diff <("$TMP/build/strfuzz") "$TMP/strfuzz.expected" >/dev/null \
    && say ok "seed $seed: 250 random parse/str/token cases match Python" || say FAIL "strfuzz seed $seed differs"
done

echo "== read_line"
tools/nkbuild -f "$A/readline_fuzz.asm" >/dev/null 2>&1
n=0
for seed in $(seq 1 25); do
  python3 -I "$A/readline_model.py" $seed "$TMP/c"
  cmp -s <("$A/build/readline_fuzz" < "$TMP/c.in") "$TMP/c.expected" || { say FAIL "read_line seed $seed (file)"; continue; }
  python3 -I -c '
import os, random, sys
d = open(sys.argv[1], "rb").read(); r = random.Random(int(sys.argv[2])); i = 0
while i < len(d):
    n = r.choice([1, 2, 3, 7, 100, 4096, 70000]); os.write(1, d[i:i+n]); i += n' "$TMP/c.in" $seed \
    | "$A/build/readline_fuzz" | cmp -s - "$TMP/c.expected" || { say FAIL "read_line seed $seed (pipe)"; continue; }
  n=$((n+1))
done
say ok "$n of 25 random inputs match, from a file and from a pipe in random chunks"

echo "== programs in the docs"
out=$(python3 -I "$A/doc_programs.py" "$TMP/docs")
[[ $? -eq 0 ]] && say ok "${out%%$'\n'*}" || { say FAIL "docs programs"; echo "$out"; }

echo "$fail failed"
exit $(( fail > 0 ))
