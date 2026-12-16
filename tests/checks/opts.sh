# opts.inc: command-line options from a table (tests/opts_test.asm, a
# Python model of the parser), and the programs that use it (seek, ff).
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== command-line options (opts.inc)"
OT=tests/build/opts_test

# --- help and version, exactly
a=$($OT -h); rc=$?
[[ $rc -eq 0 && "$a" == "$(cat tests/opts_test.help)" ]] && ok "opts: -h prints the help (usage, description, aligned options, a too-wide one on two lines, epilog), exit 0" || bad "opts help" "rc=$rc $(diff <(echo "$a") tests/opts_test.help | head -5)"
a=$(OPTT_MODE=4 $OT --help)
[[ "$a" == "$(cat tests/opts_test.help-long)" ]] && ok "opts: the help of an OPTS_LONG_ONLY table (-name, -h, -help)" || bad "opts help, long only" "$(diff <(echo "$a") tests/opts_test.help-long | head -5)"
a=$($OT -a --version x 2>&1); rc=$?
[[ $rc -eq 0 && "$a" == "optt 1.0" ]] && ok "opts: --version prints the version, exit 0" || bad "opts version" "rc=$rc $a"

# --- every message, exactly
U="usage: optt [options] FILE...   (optt -h: help)"
nbad=0; first=""; n=0
while IFS='|' read -r env args want; do
  n=$((n+1))
  # shellcheck disable=SC2086
  got=$(env $env $OT $args 2>&1 >/dev/null); rc=$?
  if [[ $rc -ne 2 || "$got" != "optt: $want"$'\n'"$U" ]]; then nbad=$((nbad+1)); [[ -z $first ]] && first="$args: rc=$rc $got"; fi
done <<'EOF'
X=0|-q|unknown option -q
X=0|-aqb|unknown option -q
X=0|--nope=3|unknown option --nope
X=0|--ver|option --ver is ambiguous: --verbose --verbatim --version
X=0|-j|option -j needs a value
X=0|x --output|option --output needs a value
X=0|--all=1|option --all takes no value
X=0|-jx|option -j: 'x' is not a number
X=0|--jobs=65|option --jobs: '65' is out of range (1 to 64)
X=0|-n 18446744073709551616|option -n: '18446744073709551616' is not a number
X=0|-s 4q|option -s: '4q' is not a size (like 4096, 10k, 2M, 1G)
X=0|-s 16777216T|option -s: '16777216T' is not a size (like 4096, 10k, 2M, 1G)
X=0|-k old|option -k: 'old' is not one of: oldest, newest, shortest, first
X=0|-g1 -g2 --glob 3 -g4|option -g given more than 3 times
X=0|-x zz|option -x: not a hex number
OPTT_MIN=2|x|missing operand
OPTT_MAX=1|x y z|extra operand 'y'
OPTT_MODE=2|x -a y|'y' must come before the options
OPTT_MODE=4|-qq|unknown option -qq
OPTT_MODE=4|-ver|option -ver is ambiguous: -verbose -verbatim -version
X=0|fail|something is wrong with 'fail' (42)
EOF
(( nbad == 0 )) && ok "opts: all $n kinds of mistake give the right message, the usage line and exit 2 (opts_fail too)" || bad "opts messages" "$nbad of $n wrong; $first"

# --- the forms, by hand
a=$($OT -avb file -vj4 --jobs 5 --size=2M -o out -- -a - 2>&1)
w=$'all=1 b=1 verbose=2 verbatim=0 jobs=5 number=0 size=2097152\noutput=out keep=-1 hex=-1 z=0 long=0 globs=0:\noperands=3: [file] [-a] [-]'
[[ "$a" == "$w" ]] && ok "opts: -avb, -vj4, --jobs 5, --size=2M, options after operands, -- and - as operands" || bad "opts forms" "$a"
a=$(OPTT_MODE=1 $OT -a x -b 2>&1 | tail -1); b=$(OPTT_MODE=6 $OT d1 d2 -size 4k -all 2>&1 | tail -1)
[[ "$a" == "operands=2: [x] [-b]" && "$b" == "operands=2: [d1] [d2]" ]] && ok "opts: OPTS_IN_ORDER stops at the first operand; OPTS_OPERANDS_FIRST + OPTS_LONG_ONLY (find style)" || bad "opts modes" "$a | $b"

# --- random argument vectors against the model
out=$(python3 -I tests/opts_model.py $OT tests/opts_test.help tests/opts_test.help-long 4000 1); rc=$?
[[ $rc -eq 0 ]] && ok "opts = Python model: $out" || bad "opts model" "$out"
out=$(python3 -I tests/opts_model.py $OT tests/opts_test.help tests/opts_test.help-long 500 2 --wrong); rc=$?
[[ $rc -ne 0 ]] && ok "opts model check catches a wrong parser (no shortened names)" || bad "opts model catches a wrong parser" "$out"

# --- mistakes in the table are caught when assembling
mkdir -p "$TMP/optsbad"
printf '%%include "opts.inc"\nopts_begin t, "t"\n  opt_flag %s, "aa", x, "a"\n  opt_flag %s, "bb", x, "b"\nopts_end\nsection .bss\nx: resq 1\n' "'v'" "'v'" > "$TMP/optsbad/dup.asm"
out=$(tools/nkbuild "$TMP/optsbad/dup.asm" 2>&1) && bad "opts: a short name twice is refused" "it assembled" || { [[ "$out" == *"short option 'v' is in the table twice"* ]] && ok "opts: a short name twice in a table is an assembly error" || bad "opts dup short" "$out"; }
printf '%%include "opts.inc"\nopt_flag 0, "aa", x, "a"\nsection .bss\nx: resq 1\n' > "$TMP/optsbad/out.asm"
out=$(tools/nkbuild "$TMP/optsbad/out.asm" 2>&1) && bad "opts: an option outside a table is refused" "it assembled" || { [[ "$out" == *"must be between opts_begin and opts_end"* ]] && ok "opts: an option outside opts_begin/opts_end is an assembly error" || bad "opts outside" "$out"; }

# --- the programs that use it
tools/nkbuild apps/seek >/dev/null 2>&1; tools/nkbuild apps/ff >/dev/null 2>&1   # (their own checks run later)
S="$ROOT/apps/seek/build/seek"; F="$ROOT/apps/ff/build/ff"
printf 'one Needle\ntwo\nneedle three\n' > "$TMP/optsseek.txt"
a=$("$S" needle "$TMP/optsseek.txt" -i -N); b=$("$S" --ignore-case --no-line-number needle "$TMP/optsseek.txt"); c=$("$S" -iN needle "$TMP/optsseek.txt")
d=$(printf 'a -x b\n' | "$S" -- -x)
[[ "$a" == $'one Needle\nneedle three' && "$a" == "$b" && "$a" == "$c" && "$d" == "1:a -x b" ]] && ok "seek: options after TEXT and PATH (like grep), long names, -- before a TEXT that starts with -" || bad "seek options" "$a | $b | $c | $d"
e=$("$S" -j x needle 2>&1); rc=$?
[[ $rc -eq 2 && "$e" == $'seek: option -j: \'x\' is not a number\nusage: seek [options] TEXT [PATH...]   (seek -h: help)' ]] && ok "seek: a bad option value: message, usage, exit 2" || bad "seek bad -j" "rc=$rc $e"
h=$("$F" -h); rc=$?; e=$("$F" -name a extra 2>&1); rc2=$?
[[ $rc -eq 0 && "$h" == "usage: ff [DIR...]"*"-maxdepth N "* && $rc2 -eq 1 && "$e" == "ff: 'extra' must come before the options"* ]] && ok "ff: -h help on stdout; DIRs after the tests refused (exit 1, as find)" || bad "ff options" "rc=$rc rc2=$rc2 $e"
