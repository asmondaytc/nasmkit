# dir.inc and apps/ff: directories, tree walks, paths, glob patterns.
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== directories (dir.inc, ff)"
DT=tests/build/dir_test
FF="$ROOT/apps/ff/build/ff"
DM="python3 -I tests/dir_model.py"
D="$TMP/dir"; mkdir -p "$D"

if out=$(tools/nkbuild apps/ff 2>&1); then ok "apps/ff builds"; else bad "apps/ff builds" "$(echo "$out" | tail -5)"; fi

# --- glob_match: glibc's fnmatch (what find -name uses) and Python's fnmatch
$DM glob 7 30000 "$D/g"
$DT glob < "$D/g.in" > "$D/g.got"
if diff "$D/g.got" "$D/g.want" > "$D/d"; then ok "glob_match = fnmatch(3) on 30000 random patterns ($(grep -c 1 "$D/g.want") matches)"
else bad "glob_match vs fnmatch(3)" "$(paste "$D/g.in" "$D/g.got" "$D/g.want" | awk -F'\t' '$3!=$4' | head -5)"; fi
n=$(paste "$D/g.got" "$D/g.py" | awk '$2!="-" && $1!=$2' | wc -l)
[[ $n -eq 0 ]] && ok "glob_match = Python fnmatch on 15000 well-formed patterns" || bad "glob_match vs Python fnmatch" "$n differ"
# a model that is wrong on purpose must be caught
sed '1~97s/^0$/X/;1~97s/^1$/0/;s/^X$/1/' "$D/g.want" > "$D/g.wrong"
diff -q "$D/g.got" "$D/g.wrong" >/dev/null && bad "glob check catches a wrong answer" || ok "glob check catches a wrong answer"

# --- path_join / path_base / path_dir / path_ext against os.path
$DM path 11 4000 "$D/p"
if diff <($DT path < "$D/p.in") "$D/p.want" > "$D/d"; then ok "path_join/base/dir/ext = os.path on 4008 random paths (with cut-off sizes)"
else bad "path functions vs os.path" "$(head -6 "$D/d")"; fi

# --- the test tree
T="$D/tree"; $DM tree "$T"
locked_ok=1; [[ $(id -u) -eq 0 ]] && locked_ok=0      # root reads everything
if diff <($DT list "$T" | LC_ALL=C sort) <($DM list "$T") > "$D/d"; then ok "dir_open/dir_next: names and types of a directory"; else bad "dir_next" "$(head -6 "$D/d")"; fi
if diff <($DT list "$T/big" | LC_ALL=C sort) <($DM list "$T/big") > /dev/null; then ok "dir_next: 3000 entries (several getdents64 batches)"; else bad "dir_next: 3000 entries"; fi
[[ -z "$($DT list "$T/src/empty")" ]] && ok "dir_next: an empty directory" || bad "dir_next: empty directory"
out=$($DT list "$T/README" 2>&1); [[ "$out" == *"Not a directory"* ]] && ok "dir_open on a file: ENOTDIR" || bad "dir_open on a file" "$out"
s=( "$T" "$T/README" "$T/loop" "$T/src-link" "$T/dangling" "$T/pipe" "$T/missing" "$T/README/x" )
if diff <($DT stat "${s[@]}") <($DM stat "${s[@]}") > "$D/d"; then ok "file_type/file_size/is_dir = os.lstat/os.stat (links, fifo, errors)"; else bad "file_type/size/is_dir" "$(cat "$D/d")"; fi

walkcmp() {   # NAME ROOT : dir_test walk (sorted) against the os.listdir model
  local got; got=$($DT walk "$2" - - | sort)
  if diff <(echo "$got") <($DM walk "$2" - - | sort) > "$D/d"; then ok "$1"; else bad "$1" "$(head -8 "$D/d")"; fi
}
if (( locked_ok )); then walkcmp "dir_walk = Python model: types, depths, unreadable dir, links not followed" "$T"
else skp "dir_walk vs model" "running as root"; fi
walkcmp "dir_walk with a trailing slash on the start" "$T/src/"
out=$($DT walk "$T" - skipme)
[[ "$out" == *" $T/skipme"$'\n'* && "$out" != *"/skipme/inner"* && "$out" == *"/src/lib/deep/er/x.txt"* ]] && ok "dir_walk: WALK_SKIP leaves one directory out" || bad "WALK_SKIP" "$(echo "$out" | grep skipme)"
out=$($DT walk "$T" deep -)
[[ "$(echo "$out" | tail -2 | head -1)" == *"/src/lib/deep" && "$(echo "$out" | tail -1)" == "result 1 errors "* ]] && ok "dir_walk: WALK_STOP ends the walk at once (result 1)" || bad "WALK_STOP" "$(echo "$out" | tail -3)"
out=$($DT walk "$T/missing" - -)
[[ "$out" == $'0 E2 '"$T/missing"$'\nresult 0 errors 1' ]] && ok "dir_walk: a missing start is reported through the callback" || bad "walk missing start" "$out"
out=$($DT walk "$T/README" - -)
[[ "$out" == $'0 8 '"$T/README"$'\nresult 0 errors 0' ]] && ok "dir_walk: a file as the start" || bad "walk a file" "$out"
long=$(printf 'x%.0s' {1..4100})
out=$($DT walk "$long" - -); [[ "$out" == *"0 E36 "* && "$out" == *"errors 1" ]] && ok "dir_walk: a start path longer than PATH_MAX" || bad "walk long start" "${out:0:80}"

# a chain of directories longer than PATH_MAX: the walk reports where it stops
$DM deep "$D/deep"
got=$($DT walk "$D/deep" - - | sort)
if diff <(echo "$got") <($DM walk "$D/deep" - - | sort) > "$D/d"; then ok "dir_walk: paths past PATH_MAX give ENAMETOOLONG, the rest is walked"; else bad "walk deep" "$(head -4 "$D/d" | cut -c1-120)"; fi
# more levels than NK_WALK_MAX_DEPTH (512): -ELOOP, and no crash
mkdir "$D/many"; python3 -I -c "
import os,sys; os.chdir(sys.argv[1])
for i in range(600): os.mkdir('d'); os.chdir('d')" "$D/many"
out=$($DT walk "$D/many" - -)
[[ "$(echo "$out" | grep -c ' E40 ')" -eq 1 && "$(echo "$out" | grep -c ' 4 ')" -eq 513 && "$out" == *"errors 1" ]] && ok "dir_walk: NK_WALK_MAX_DEPTH stops 600 levels with ELOOP" || bad "walk depth limit" "$(echo "$out" | tail -2)"

# --- dir_walk_parallel: the same reports as dir_walk (any order)
pwcmp() {   # NAME ROOT THREADS : sorted pwalk against sorted walk
  local a b; a=$($DT walk "$2" - - | sort); b=$($DT pwalk "$2" - - "$3" | sort)
  if [[ "$a" == "$b" ]]; then ok "$1"; else bad "$1" "$(diff <(echo "$a") <(echo "$b") | head -6)"; fi
}
pwcmp "dir_walk_parallel = dir_walk, 1 thread (types, depths, unreadable dir, links)" "$T" 1
pwcmp "dir_walk_parallel = dir_walk, 4 threads" "$T" 4
pwcmp "dir_walk_parallel = dir_walk, one thread per CPU" "$T" 0
pwcmp "dir_walk_parallel: paths past PATH_MAX give ENAMETOOLONG" "$D/deep" 4
pwcmp "dir_walk_parallel: 600 levels stop at NK_WALK_MAX_DEPTH with ELOOP" "$D/many" 4
pwcmp "dir_walk_parallel: a missing start" "$T/missing" 4
pwcmp "dir_walk_parallel: a file as the start" "$T/README" 4
pwcmp "dir_walk_parallel: a start path longer than PATH_MAX" "$long" 4
# a wide tree, many times: 1500 directories, 6000 files
python3 -I -c "
import os,sys
r=sys.argv[1]
for i in range(30):
  for j in range(50):
    d=os.path.join(r,'a%d'%i,'b%d'%j); os.makedirs(d)
    for k in range(4): open(os.path.join(d,'f%d'%k),'w').close()" "$D/wide"
want=$($DT walk "$D/wide" - - | sort); n=0
for i in 1 2 3 4 5 6 7 8 9 10; do [[ "$($DT pwalk "$D/wide" - - 0 | sort)" == "$want" ]] && n=$((n+1)); done
[[ $n -eq 10 ]] && ok "dir_walk_parallel: 7531 entries, 10 runs on all CPUs, all the same as dir_walk" || bad "pwalk wide" "$n of 10 the same"
out=$($DT pwalk "$T" - skipme 4)
[[ "$out" == *" $T/skipme"$'\n'* && "$out" != *"/skipme/inner"* && "$out" == *"/src/lib/deep/er/x.txt"* ]] && ok "dir_walk_parallel: WALK_SKIP leaves one directory out" || bad "pwalk WALK_SKIP" "$(echo "$out" | grep skipme)"
out=$($DT pwalk "$D/wide" b3 - 4); total=$(echo "$want" | wc -l)
[[ "$(echo "$out" | tail -1)" == "result 1 errors 0" && $(echo "$out" | wc -l) -lt $((total / 2)) ]] && ok "dir_walk_parallel: WALK_STOP ends the walk on all threads (result 1, $(echo "$out" | wc -l) of $total reported)" || bad "pwalk WALK_STOP" "$(echo "$out" | tail -2; echo "$out" | wc -l)"

# --- ff against find(1)
ffcmp() {   # NAME "ff args" "find args"
  local name=$1 fa=$2 fb=$3 a b ra rb
  a=$(eval "$FF $fa" 2>"$D/ea"); ra=$?
  b=$(eval "find $fb" 2>"$D/eb"); rb=$?
  if [[ "$(LC_ALL=C sort <<< "$a")" == "$(LC_ALL=C sort <<< "$b")" && $ra -eq $rb ]]; then ok "ff = find: $name"
  else bad "ff = find: $name" "$(diff <(LC_ALL=C sort <<< "$a") <(LC_ALL=C sort <<< "$b") | head -5; echo "ff rc=$ra find rc=$rb")"; fi
}
if (( locked_ok )); then
  ffcmp "whole tree (unreadable dir: exit 1)" "'$T'" "'$T'"
  [[ "$(cat "$D/ea")" == "ff: $T/locked: Permission denied" ]] && ok "ff reports the unreadable directory" || bad "ff unreadable dir message" "$(cat "$D/ea")"
fi
cd "$T"
ffcmp "no DIR: the current directory" "-maxdepth 1" "-maxdepth 1"
ffcmp "several DIRs" "src docs 'with space'" "src docs 'with space'"
ffcmp "-name '*.txt' in the current directory" "-name '*.txt'" "-name '*.txt'"
cd "$ROOT"
ffcmp "-name with a set" "'$T/src' '$T/docs' -name '[a-c]*'" "'$T/src' '$T/docs' -name '[a-c]*'"
ffcmp "-name with an escaped *" "'$T' -maxdepth 1 -name 'star\\*name'" "'$T' -maxdepth 1 -name 'star\\*name'"
ffcmp "-name '?mark' style and hidden files" "'$T/.hidden' '$T/q?mark' -name '*'" "'$T/.hidden' '$T/q?mark' -name '*'"
ffcmp "-type d" "'$T/src' '$T/docs' -type d" "'$T/src' '$T/docs' -type d"
ffcmp "-type f, files with spaces" "'$T/docs' '$T/with space' -type f" "'$T/docs' '$T/with space' -type f"
ffcmp "-type l (links listed, not followed)" "'$T' -maxdepth 1 -type l" "'$T' -maxdepth 1 -type l"
ffcmp "-type p" "'$T' -maxdepth 1 -type p" "'$T' -maxdepth 1 -type p"
ffcmp "-size +N" "'$T/src' '$T/docs' '$T/big' -size +100" "'$T/src' '$T/docs' '$T/big' -size +100c"
ffcmp "-size -N" "'$T/big' -size -3c" "'$T/big' -size -3c"
ffcmp "-size N" "'$T/big' -size 6" "'$T/big' -size 6c"
ffcmp "-size +1k" "'$T' -maxdepth 1 -size +1k" "'$T' -maxdepth 1 -size +1k"
for n in 0 1 2 3; do ffcmp "-maxdepth $n" "'$T/src' -maxdepth $n" "'$T/src' -maxdepth $n"; done
ffcmp "all tests at once" "'$T/src' '$T/docs' '$T/big' -name '*.*' -type f -size -1001 -maxdepth 2" "'$T/src' '$T/docs' '$T/big' -maxdepth 2 -name '*.*' -type f -size -1001c"
ffcmp "start with a trailing slash" "'$T/src/' -name 'src'" "'$T/src/' -name 'src'"
ffcmp "a link to a directory as the start" "'$T/src-link' -name '*'" "'$T/src-link' -name '*'"
ffcmp "a missing DIR (exit 1)" "'$T/missing' '$T/src/empty'" "'$T/missing' '$T/src/empty'"
ffcmp "-maxdepth 0 skips the unreadable dir" "'$T/locked' -maxdepth 0" "'$T/locked' -maxdepth 0"
a=$($FF "$D/deep" 2>"$D/ea"); ra=$?
b=$(find "$D/deep" | awk 'length($0) < 4096')
[[ "$a" == "$b" && $ra -eq 1 && "$(cat "$D/ea")" == *"File name too long"* ]] && ok "ff on paths past PATH_MAX: the rest, an error, exit 1" || bad "ff deep" "rc=$ra $(head -c 200 "$D/ea")"
[[ "$($FF "$T/big" | wc -l)" -eq 3001 ]] && ok "ff: output buffered across 64 KiB" || bad "ff big output"
for bad_args in "-name" "-type x" "-size 5q" "-size" "-maxdepth x" "-bogus" "-name a extra"; do
  out=$($FF $bad_args 2>&1 >/dev/null); rc=$?
  [[ $rc -eq 1 && "$out" == ff:* ]] || { bad "ff rejects: $bad_args" "rc=$rc $out"; continue; }
  ok "ff rejects: $bad_args"
done
chmod -R u+rwx "$T/locked" 2>/dev/null
