# apps/seek: text search on all cores, checked against GNU grep -rF.
# Sourced by tests/run.sh (helpers ok/bad/skp/check, $ROOT, $TMP).
echo "== seek (text search)"
S="$ROOT/apps/seek/build/seek"
GREP="env LC_ALL=C /usr/bin/grep"      # GNU grep itself, not a shell function
C="$TMP/seek"
if out=$(tools/nkbuild apps/seek 2>&1); then ok "apps/seek builds"; else bad "apps/seek builds" "$(echo "$out" | tail -5)"; fi
python3 -I tests/seek_corpus.py "$C"

# --- one thread: the same bytes as grep, in the same order
n=0; nbad=0; first=""
for text in needle Needle eta foo_bar a x1 "lambda mu" "needle in the first"; do
  for m in "" -i -w -iw -N -l -c; do
    ga=(-r -F)
    case $m in -N) ;; -l|-c) ga+=("$m") ;; "") ga+=(-n) ;; *) ga+=(-n "$m") ;; esac
    a=$("$S" -j 1 -. $m "$text" "$C")
    g=$($GREP "${ga[@]}" "$text" "$C")
    [[ $m == -c ]] && g=$(/usr/bin/grep -v ':0$' <<< "$g")   # grep -c also lists 0
    n=$((n+1))
    if [[ "$a" != "$g" ]]; then nbad=$((nbad+1)); [[ -z $first ]] && first="'$text' $m: $(diff <(echo "$a") <(echo "$g") | head -4)"; fi
  done
done
lines=$($GREP -r -F -n needle "$C" | wc -l)
(( nbad == 0 )) && ok "seek -j 1 = grep -rF byte for byte, same file order ($n cases: -i -w -l -c -N, 1-byte and long texts; $lines lines for 'needle')" || bad "seek vs grep" "$nbad of $n differ; $first"

# --- all threads: the same lines; each file's lines together
nbad=0
for text in needle eta "lambda mu"; do
  for m in "" -iw -c; do
    ga=(-r -F); case $m in -c) ga+=(-c) ;; "") ga+=(-n) ;; *) ga+=(-n "$m") ;; esac
    g=$($GREP "${ga[@]}" "$text" "$C" | /usr/bin/grep -v ':0$' | sort)
    for r in 1 2 3; do [[ "$("$S" -. $m "$text" "$C" | sort)" == "$g" ]] || nbad=$((nbad+1)); done
  done
done
split=$("$S" -. needle "$C" | awk -F: '{print $1}' | uniq | sort | uniq -d | wc -l)
(( nbad == 0 && split == 0 )) && ok "seek on all threads: the same lines as grep (27 runs); every file's lines in one piece (also a file with over 64 KiB of output)" || bad "seek parallel" "$nbad runs differ, $split files split"

# --- hidden files, -g, the current folder
a=$("$S" -l needle "$C" | /usr/bin/grep -c '/\.'); b=$("$S" -l -. needle "$C" | /usr/bin/grep -c '/\.')
[[ $a -eq 0 && $b -eq 2 ]] && ok "seek skips hidden files and folders, -. searches them" || bad "seek hidden" "$a $b"
a=$("$S" -j 1 -. -g 'f1*' -g 'exact*' needle "$C"); g=$($GREP -r -F -n --include='f1*' --include='exact*' needle "$C")
[[ "$a" == "$g" && -n "$a" ]] && ok "seek -g GLOB (twice) = grep --include" || bad "seek -g" "$(diff <(echo "$a") <(echo "$g") | head -3)"
# (stdin from /dev/null: with a pipe or a file as stdin, seek reads that instead)
a=$(cd "$C" && "$S" -j 1 -. needle < /dev/null | head -3); g=$(cd "$C" && $GREP -r -F -n needle | head -3)
[[ "$a" == "$g" && "$a" != ./* ]] && ok "seek with no PATH: the current folder, paths without ./ (like grep -r)" || bad "seek no path" "$a"
ln -s "$C" "$TMP/seeklink"; ln -s "$C/only.txt" "$TMP/seekfile"
a=$("$S" -j 1 -. needle "$TMP/seeklink" "$TMP/seekfile"); g=$($GREP -r -F -n needle "$TMP/seeklink" "$TMP/seekfile")
[[ "$a" == "$g" && -n "$a" ]] && ok "seek follows a link given as PATH (folder or file), like grep -r" || bad "seek link argument" "$(diff <(echo "$a") <(echo "$g") | head -3)"
a=$("$S" needle "$C/first_last.txt"); [[ "$a" == "1:needle in the first and last bytes needle" ]] && ok "seek with one file: no path in front" || bad "seek one file" "$a"

# --- binary files, standard input, exit status, errors
printf 'text\0more needle here\nneedle\n' > "$TMP/bin.dat"
a=$("$S" needle "$TMP/bin.dat" "$C/only.txt"); b=$("$S" -a needle "$TMP/bin.dat" | tr '\0' @); l=$("$S" -l needle "$TMP/bin.dat")
[[ "$a" == "$TMP/bin.dat: binary file matches"$'\n'"$C/only.txt:1:needle" && "$b" == $'1:text@more needle here\n2:needle' && "$l" == "$TMP/bin.dat" ]] \
  && ok "seek: binary files (a NUL in the first 8 KiB) say 'binary file matches'; -a shows the lines; -l lists them" || bad "seek binary" "$a | $b | $l"
a=$(printf 'one\ntwo needle\nthree\n' | "$S" needle); b=$("$S" -c needle < "$C/big.txt"); g=$($GREP -c needle "$C/big.txt")
[[ "$a" == "2:two needle" && "$b" == "$g" ]] && ok "seek reads standard input when it is a pipe or a file" || bad "seek stdin" "$a | $b vs $g"
"$S" needle "$C" >/dev/null; r1=$?; "$S" zzzzz "$C" >/dev/null; r2=$?; out=$("$S" -q needle "$C"); r3=$?; "$S" -q zzzzz "$C"; r4=$?
[[ $r1 -eq 0 && $r2 -eq 1 && $r3 -eq 0 && -z "$out" && $r4 -eq 1 ]] && ok "seek exit status: 0 found, 1 not found; -q prints nothing" || bad "seek exit status" "$r1 $r2 $r3 $r4 '$out'"
"$S" >/dev/null 2>&1; r1=$?; "$S" "" "$C" >/dev/null 2>&1; r2=$?; "$S" -k x >/dev/null 2>&1; r3=$?; h=$("$S" -h); r4=$?
[[ $r1 -eq 2 && $r2 -eq 2 && $r3 -eq 2 && $r4 -eq 0 && "$h" == "usage: seek"* ]] && ok "seek: no text, empty text, bad option: exit 2; -h: help" || bad "seek usage" "$r1 $r2 $r3 $r4"
if [[ $(id -u) -ne 0 ]]; then
  mkdir -p "$TMP/seekerr/locked"; echo needle > "$TMP/seekerr/ok.txt"; echo needle > "$TMP/seekerr/no.txt"; chmod 000 "$TMP/seekerr/no.txt" "$TMP/seekerr/locked"
  out=$("$S" needle "$TMP/seekerr" "$TMP/missing" 2>"$TMP/seekerr.e"); rc=$?; chmod 700 "$TMP/seekerr/locked"; chmod 600 "$TMP/seekerr/no.txt"
  e=$(sort "$TMP/seekerr.e")
  [[ $rc -eq 2 && "$out" == "$TMP/seekerr/ok.txt:1:needle" && "$e" == *"seek: $TMP/missing: No such file or directory"* && "$e" == *"seek: $TMP/seekerr/locked: Permission denied"* && "$e" == *"seek: $TMP/seekerr/no.txt: Permission denied"* ]] \
    && ok "seek: unreadable file and folder, missing path reported; the rest still searched; exit 2" || bad "seek errors" "rc=$rc $out / $e"
fi

# --- colors on a terminal, NO_COLOR
a=$(script -qfec "$S needle $C/first_last.txt" /dev/null | cat -v)
b=$(NO_COLOR=1 script -qfec "$S needle $C/first_last.txt" /dev/null | cat -v)
[[ "$a" == *'^[[32m1^[[0m:^[[1;31mneedle^[[0m in the first and last bytes ^[[1;31mneedle^[[0m'* && "$b" == *'1:needle in the first'* && "$b" != *'^['* ]] \
  && ok "seek colors line numbers and every match on a terminal; NO_COLOR turns it off" || bad "seek colors" "$a | $b"

# --- -E: regular expressions, against grep -E
n=0; nbad=0; first=""
for pat in 'ne+dle' '^needle' 'needle$' 'n[a-e]+dle' '(foo|bar)_?b' 'eta|theta' '[A-Z]{3,}' 'a.c' '^$' '(alpha|beta) (gamma|Delta)' 'e[^a-z]' 'needle(s|_)' '\(' '^' 'a*'; do
  for m in "" -i -w -iw -c -l; do
    ga=(-r -E); case $m in -l|-c) ga+=("$m") ;; "") ga+=(-n) ;; *) ga+=(-n "$m") ;; esac
    a=$("$S" -E -j 1 -. $m "$pat" "$C" < /dev/null)
    g=$($GREP "${ga[@]}" "$pat" "$C")
    [[ $m == -c ]] && g=$(/usr/bin/grep -v ':0$' <<< "$g")
    n=$((n+1))
    if [[ "$a" != "$g" ]]; then nbad=$((nbad+1)); [[ -z $first ]] && first="'$pat' $m: $(diff <(echo "$a") <(echo "$g") | head -4)"; fi
  done
done
(( nbad == 0 )) && ok "seek -E = grep -E byte for byte, same order ($n cases: classes, anchors, alternatives, counts, empty matches; -i -w -c -l)" || bad "seek -E vs grep -E" "$nbad of $n differ; $first"
a=$("$S" -E -. 'n[a-e]+dle|foo_bar' "$C" | sort); g=$($GREP -rnE 'n[a-e]+dle|foo_bar' "$C" | sort)
[[ "$a" == "$g" ]] && ok "seek -E on all threads (one compiled pattern shared): the same lines as grep" || bad "seek -E threads" "$(diff <(echo "$a") <(echo "$g") | head -3)"
out=$("$S" -E 'a(b' "$C" 2>&1); rc=$?
[[ $rc -eq 2 && "$out" == "seek: bad pattern: missing ) (at byte 1 of a(b)" ]] && ok "seek -E: a bad pattern is explained, exit 2" || bad "seek -E bad pattern" "rc=$rc $out"
a=$(script -qfec "$S -E 'ne+dle|x1' $C/first_last.txt" /dev/null | cat -v)
[[ "$a" == *'^[[1;31mneedle^[[0m in the first and last bytes ^[[1;31mneedle^[[0m'* ]] && ok "seek -E colors every match of the pattern" || bad "seek -E colors" "$a"
