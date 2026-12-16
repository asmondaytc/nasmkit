# regex.sh - regex.inc against Python's re module and grep -E, patterns that
# make backtracking matchers explode, threads, the ABI (sourced by run.sh)
echo "== regex: regular expressions (regex.inc)"

R=tests/build/regex_test
mkdir -p "$TMP/regex"
if [[ -x $R ]]; then
  check "regex: every syntax element, empty matches, anchors, loops around empty matches, \$ before a final newline, 41 bad patterns (message and offset) vs Python re" \
    python3 -I tests/regex_model.py "$ROOT/$R" "$TMP/regex" 1 fixed
  check "regex: 2500 random patterns on 10000 texts vs Python re (span, groups, fullmatch, first matching line)" \
    python3 -I tests/regex_model.py "$ROOT/$R" "$TMP/regex" 2 random 2500
  check "regex: 500 random patterns on texts of 100-3000 bytes vs Python re (cases Python backtracks on for long: linear here, self-consistent)" \
    python3 -I tests/regex_model.py "$ROOT/$R" "$TMP/regex" 3 long 500
  out=$($R abi 2>&1)
  [[ "$out" == "abi: 20 calls, 0 failures" ]] && ok "regex routines keep rbx, rbp, r12-r15, rsp, DF" || bad "regex ABI" "$out"

  # patterns that take exponential time in a backtracking matcher: here
  # linear (50 KB of 'a' then "!b"; the match is the final b)
  slow=""
  for p in '(a*)*b' '(a|a)*b' '(a|aa)*b' '(a|a?)+b' 'a*a*a*a*a*a*a*a*a*a*b' '(?:a*)*?b'; do
    out=$(timeout 10 $R time "$p" 50000 '!b' 2>&1)
    if [[ "$out" =~ ^found\ 1\ 50001\ 50002\ ms\ ([0-9]+)$ ]] && (( BASH_REMATCH[1] < 1000 )); then :; else slow+=" $p: $out;"; fi
  done
  out=$(timeout 10 $R time '(a+)+b' 50000 '!b' 2>&1)
  [[ "$out" == "found 0 "* ]] || slow+=" (a+)+b: $out;"
  out=$(timeout 10 $R time '(.*)*b' 50000 '!b' 2>&1)
  [[ "$out" == "found 1 0 50002 ms "* ]] || slow+=" (.*)*b: $out;"
  out=$(timeout 10 $R time '(a?){30}a{30}' 30 '' 2>&1)
  [[ "$out" == "found 1 0 30 ms "* ]] || slow+=" (a?){30}a{30}: $out;"
  [[ -z "$slow" ]] && ok "regex: (a*)*b, (a|a)*b, (a?){30}a{30} ... on 50 KB: linear time, right answers" || bad "regex pathological patterns" "$slow"

  out=$(timeout 60 $R threads '\d+y' 2>&1)
  [[ "$out" == $'match 1 3001 3004\nthreads ok' ]] && ok "regex: 8 threads search with one handle at once, same results" || bad "regex threads" "$out"

  # regex_find_line (DFA, and the VM alone) = grep -cE on the kit's sources
  if command -v grep >/dev/null; then
    c="$TMP/regex/corpus.txt"
    cat lib/*.asm include/*.inc docs/03\ Layers/*.md > "$c"
    diffs=""
    for p in 'proc' 'mov r[a-z0-9]+, \[' '[0-9]+\.[0-9]+' '\bnk_[a-z_]+\(' '^;.*\bthe\b.*$' \
             '(foo|bar|baz)[0-9]?' '[A-Z][a-z]+ [A-Z][a-z]+' '\w{1,10}\s*=' '[0-9]{6,}' \
             '\b[A-Z]{4}[0-9]\b' '[qz][^ ]*[qz]' '^$' '^[^;]*;$' '(^| )x[0-9a-f]+\b' 'ret$'; do
      want=$(LC_ALL=C grep -cE "$p" "$c")
      got=$($R lines "$p" "$c" | cut -d' ' -f1)
      gotvm=$($R lines "$p" "$c" vm | cut -d' ' -f1)
      [[ "$got" == "$want" && "$gotvm" == "$want" ]] || diffs+=" $p: grep $want, dfa $got, vm $gotvm;"
    done
    [[ -z "$diffs" ]] && ok "regex_find_line (DFA and VM) = grep -cE on the kit's sources, 15 patterns" || bad "regex_find_line vs grep" "$diffs"
    # patterns whose DFA has thousands of states: the 64 KiB area fills up
    # and the VM takes over
    c="$TMP/regex/ab.txt"
    python3 -I -c "
import random; r = random.Random(5)
print('\n'.join(''.join(r.choice('ab') for _ in range(r.randint(10, 80))) + r.choice(['', 'c', 'b']) for _ in range(20000)))" > "$c"
    diffs=""
    for p in 'a[ab]{12}c' 'a[ab]{12}$' 'b[ab]{3}a$' '^(a|b)*a(a|b){10}b$'; do
      want=$(LC_ALL=C grep -cE "$p" "$c")
      got=$($R lines "$p" "$c" | cut -d' ' -f1)
      gotvm=$($R lines "$p" "$c" vm | cut -d' ' -f1)
      [[ "$got" == "$want" && "$gotvm" == "$want" ]] || diffs+=" $p: grep $want, dfa $got, vm $gotvm;"
    done
    [[ -z "$diffs" ]] && ok "regex_find_line = grep -cE when the DFA runs out of room (a[ab]{12}c ...)" || bad "regex_find_line, many DFA states" "$diffs"
  else
    skp "regex_find_line vs grep -cE" "no grep"
  fi
else
  bad "regex_test was built"
fi
