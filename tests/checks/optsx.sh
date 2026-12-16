# opts.inc: commands with their own tables, optional values (--color[=WHEN]),
# negative numbers and lowercase size units (tests/optsx_test.asm, the
# Python model in tests/opts_model.py --commands).
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== command-line options: commands, optional values, negative numbers"
OX=tests/build/optsx_test

# --- the help of every table, both kinds of mode, exactly (tests/optsx_test.help)
nbad=0; first=""; n=0
for m in 0 4; do
  for c in "" run list remote "remote add" "remote remove"; do
    n=$((n+1)); key=${c:-top}; key=${key// /-}
    want=$(awk -v h="@@ $key $m" '$0 == h {p=1; next} /^@@ /{p=0} p' tests/optsx_test.help)
    # shellcheck disable=SC2086
    got=$(OPTX_MODE=$m OPTX_SUBMODE=$m $OX $c -h); rc=$?
    if [[ $rc -ne 0 || "$got" != "$want" ]]; then nbad=$((nbad+1)); [[ -z $first ]] && first="$c (mode $m): $(diff <(echo "$got") <(echo "$want") | head -4)"; fi
  done
done
(( nbad == 0 )) && ok "opts commands: -h of all $n tables (options, then Commands:, --color[=WHEN], -color[=WHEN] in long-only mode), exit 0" || bad "opts commands help" "$nbad of $n wrong; $first"
a=$($OX -v --version run 2>&1); rc=$?; b=$($OX run --version p 2>&1); rc2=$?
[[ $rc -eq 0 && "$a" == "optx 2.0" && $rc2 -eq 2 && "$b" == "optx: unknown option --version"* ]] && ok "opts commands: --version belongs to the top table only" || bad "opts commands version" "rc=$rc $a | rc=$rc2 $b"

# --- every new message, exactly: "optx: MESSAGE", then the usage line of
# the table in use with the commands in its hint
UT="usage: optx [options] COMMAND [ARGS...]   (optx -h: help)"
UR="usage: optx run [options] PROG [ARG...]   (optx run -h: help)"
UL="usage: optx list [options] [PATTERN...]   (optx list -h: help)"
UM="usage: optx remote [options] COMMAND [ARGS...]   (optx remote -h: help)"
UMR="usage: optx remote remove NAME   (optx remote rm -h: help)"
nbad=0; first=""; n=0
while IFS='|' read -r usage args want; do
  n=$((n+1))
  # shellcheck disable=SC2086
  got=$($OX $args 2>&1 >/dev/null); rc=$?
  if [[ $rc -ne 2 || "$got" != "optx: $want"$'\n'"${!usage}" ]]; then nbad=$((nbad+1)); [[ -z $first ]] && first="$args: rc=$rc $got"; fi
done <<'EOF2'
UT||missing command
UT|-v|missing command
UT|frob|unknown command 'frob'
UT|ru|unknown command 'ru'
UT|-c always|unknown command 'always'
UT|-- -x|unknown command '-x'
UM|remote -n|missing command
UM|remote frob|unknown command 'frob'
UMR|remote rm a b|extra operand 'b'
UR|run|missing operand
UR|run fail|something is wrong with 'fail'
UT|-o -101 run p|option -o: '-101' is out of range (-100 to 100)
UT|--offset=101 run p|option --offset: '101' is out of range (-100 to 100)
UT|-o5- run p|option -o: '5-' is not a number
UT|-o - run p|option -o: '-' is not a number
UT|-o --5 run p|option -o: '--5' is not a number
UR|run -p -21 p|option -p: '-21' is out of range (at least -20)
UR|run -q11 p|option -q: '11' is out of range (at most 10)
UR|run -n -9223372036854775809 p|option -n: '-9223372036854775809' is not a number
UR|run --nice=9223372036854775808 p|option --nice: '9223372036854775808' is not a number
UR|run -5 p|unknown option -5
UL|list -15|unknown option -5
UT|-c=x run p|option -c: '=x' is not one of: never, always, auto
UT|--color= run p|option --color: '' is not one of: never, always, auto
UR|run --jobs=0 p|option --jobs: '0' is out of range (1 to 64)
UR|run -m4q p|option -m: '4q' is not a size (like 4096, 10k, 2M, 1G)
UR|run -dz p|option -d: not a hex number
UR|run -e|option -e needs a value
UR|run --trace=1 p|option --trace takes no value
UR|run --version p|unknown option --version
UL|list -g1 -g2 -g -g|option -g given more than 3 times
UL|list --sort=x|option --sort: 'x' is not one of: name, size, time
EOF2
(( nbad == 0 )) && ok "opts commands: all $n new mistakes give the right message and the usage line of the table in use (optx remote rm -h), exit 2" || bad "opts commands messages" "$nbad of $n wrong; $first"

# --- the forms, by hand
a=$($OX -vc -o -5 run -vj -l -m -d --nice=-3 -p+5 -q -9 prog -x 2>&1)
w=$'verbose=2 color=1 offset=-5 trace=1 nice=-3 prio=5 quota=-9 jobs=4\nlog=run.log mem=1048576 debug=1 env=- one=0 all=0 sort=-1 dry=0 fetch=0 globs=0:\ntable=run command=0/-1 operands=1: [prog]'
[[ "$a" == "$w" ]] && ok "opts: optional values given alone take the table's value (-c, -j, -l, -m, -d: FUNC(0)); -o -5, --nice=-3, -p+5; global options before the command" || bad "opts optional/negative" "$a"
a=$($OX --color=never run -j7 --log=x --mem=2g -d1f x 2>&1 | head -2)
w=$'verbose=0 color=0 offset=0 trace=0 nice=0 prio=0 quota=0 jobs=7\nlog=x mem=2147483648 debug=31 env=- one=0 all=0 sort=-1 dry=0 fetch=0 globs=0:'
b=$($OX run -j 9 2>&1 | tail -1)
[[ "$a" == "$w" && "$b" == "table=run command=0/-1 operands=1: [9]" ]] && ok "opts: an optional value only attached (-j7, --log=x, -d1f); -j 9 leaves 9 an operand" || bad "opts optional attached" "$a | $b"
a=$($OX list -1 -o-7 -g -gx --glob --sort pat 2>&1 | tail -2); b=$($OX remote -n add -f origin url 2>&1 | tail -2)
[[ "$a" == $'log=- mem=0 debug=-1 env=- one=1 all=0 sort=0 dry=0 fetch=0 globs=3: [*] [x] [*]\ntable=list command=1/-1 operands=1: [pat]' && "$b" == *$'dry=1 fetch=1 globs=0:\ntable=remote-add command=2/0 operands=2: [origin] [url]' ]] && ok "opts: a digit option (-1), -o-7, an optional list value; nested commands (remote add) with options at each level" || bad "opts list/nested" "$a | $b"

# --- lowercase size units (as M, G, T), in the first test program
a=$(tests/build/opts_test -s 1m x | head -1); b=$(tests/build/opts_test --size=2g x | head -1); c=$(tests/build/opts_test -s1t x | head -1)
[[ "$a" == *"size=1048576" && "$b" == *"size=2147483648" && "$c" == *"size=1099511627776" ]] && ok "opt_size: m, g, t as M, G, T (1m, 2g, 1t)" || bad "opt_size lowercase" "$a | $b | $c"

# --- random argument vectors against the model
out=$(python3 -I tests/opts_model.py --commands $OX tests/optsx_test.help 3000 1); rc=$?
[[ $rc -eq 0 ]] && ok "opts commands = Python model: $out" || bad "opts commands model" "$out"
caught=""
for w in prefix optional signed; do
  python3 -I tests/opts_model.py --commands $OX tests/optsx_test.help 500 2 --wrong=$w >/dev/null || caught="$caught $w"
done
[[ "$caught" == " prefix optional signed" ]] && ok "opts commands model check catches wrong parsers (no shortened names; an optional value from the next argument; no + sign)" || bad "opts commands model catches wrong parsers" "caught:$caught"

# --- mistakes in a table are caught when assembling
mkdir -p "$TMP/optsxbad"
nbad=0; first=""; n=0
while IFS='|' read -r body want; do
  n=$((n+1))
  printf '%%include "opts.inc"\nopts_begin s, "s"\nopts_end\nopts_begin t, "t"\n%s\nopts_end\nsection .bss\nx: resq 1\n' "$(printf '%b' "$body")" > "$TMP/optsxbad/t$n.asm"
  out=$(tools/nkbuild "$TMP/optsxbad/t$n.asm" 2>&1)
  if [[ $? -eq 0 || "$out" != *"$want"* ]]; then nbad=$((nbad+1)); [[ -z $first ]] && first="$body: $(echo "$out" | grep -i error | head -2)"; fi
done <<'EOF2'
  opt_flag 'a', "all", x, "a"\n  opt_optional "1"|opt_optional must follow an option that takes a value
  opt_optional "1"|opt_optional must follow an option that takes a value
  opt_string 'a', "all", x, "F", "a"\n  opt_optional "1"\n  opt_optional "2"|opt_optional must follow an option that takes a value
  opt_string 'a', "all", x, "F", "a"\n  opt_optional 0|opt_optional 0 is only for opt_call
  opts_command "run", s, "a"\n  opts_command "run", s, "b"|command "run" is in the table twice
  opts_command "-r", s, "a"|a command name cannot start with '-'
  opts_command "run", s, "a"\n  opts_operands 1, 1|a table with commands has no operands
  opts_command "run", s, "a"\n  opts_mode OPTS_OPERANDS_FIRST|a table with commands cannot have its operands first
  opt_number 'n', "n", x, "N", "n", -5, -10|opt_number: MAX is below MIN
EOF2
(( nbad == 0 )) && ok "opts: all $n mistakes with opt_optional, opts_command and signed ranges are assembly errors" || bad "opts table errors" "$nbad of $n wrong; $first"
