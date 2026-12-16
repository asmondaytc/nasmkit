echo "== dupes (duplicate-file finder)"
if out=$(tools/nkbuild apps/dupes 2>&1); then ok "dupes builds"; else bad "dupes builds" "$out"; fi
D="$ROOT/apps/dupes/build/dupes"
mkdir -p "$TMP/dupes"
# 30 random trees with traps, against a Python model (in parallel)
out=$(seq 1 30 | TMPDIR="$TMP/dupes" xargs -P "$(nproc)" -I{} python3 -I tests/dupes/model.py "$D" {} 2>&1)
[[ -z "$out" ]] && ok "dupes -p matches a Python model on 30 random trees (sizes, first-4K and last-byte traps, hard and symbolic links, -z -m -n -s -d)" \
  || bad "dupes model" "$(head -20 <<< "$out")"
# a fixed tree: the human report, exactly
T="$TMP/dupes/fixed"; mkdir -p "$T/a/b" "$T/c"
echo hello > "$T/a/x.txt"; echo hello > "$T/c/y.txt"; echo hello > "$T/a/b/z.txt"; echo other > "$T/a/o.txt"
head -c 100000 /dev/zero | tr '\0' 'q' > "$T/a/big"; cp "$T/a/big" "$T/c/big2"
cp "$T/a/big" "$T/c/big3"; printf 'x' | dd of="$T/c/big3" bs=1 seek=99999 conv=notrunc 2>/dev/null
ln "$T/a/big" "$T/a/b/hardlink"; ln -s "$T/a/x.txt" "$T/c/symlink"; : > "$T/e1"; : > "$T/e2"
want="2 identical files, 97.7 KiB each (97.7 KiB wasted):
  $T/a/b/hardlink
      also named $T/a/big (a hard link: the same file)
  $T/c/big2

3 identical files, 6 B each (12 B wasted):
  $T/a/b/z.txt
  $T/a/x.txt
  $T/c/y.txt

2 groups of identical files: 3 extra copies, 97.7 KiB wasted (8 files compared)."
got=$("$D" "$T"); [[ "$got" == "$want" ]] && ok "dupes: the report (sizes, hard links, order, summary)" || bad "dupes report" "$(diff <(echo "$want") <(echo "$got"))"
got=$("$D" -q "$T" "$T" "$T/a"); [[ "$got" == "2 groups of identical files: 3 extra copies, 97.7 KiB wasted (8 files compared)." ]] \
  && ok "dupes: a folder named twice counts once" || bad "dupes overlap" "$got"
got=$("$D" -z -q "$T"); [[ "$got" == "3 groups"* ]] && ok "dupes -z: empty files count" || bad "dupes -z" "$got"
mkdir -p "$TMP/dupes/none"; echo a > "$TMP/dupes/none/1"; echo b > "$TMP/dupes/none/2"
got=$("$D" "$TMP/dupes/none"); [[ "$got" == "No duplicate files (2 files compared)." ]] && ok "dupes: no duplicates" || bad "dupes none" "$got"
if [[ $(id -u) -ne 0 ]]; then
  mkdir -p "$T/locked"; echo hello > "$T/locked/w.txt"; chmod 000 "$T/locked"
  got=$("$D" -q "$T" 2>&1); rc=$?; chmod 700 "$T/locked"
  [[ $rc -eq 1 && "$got" == *"dupes: $T/locked: Permission denied"* && "$got" == *"2 groups"* ]] \
    && ok "dupes: an unreadable folder is reported, the rest still searched, exit 1" || bad "dupes unreadable" "rc=$rc $got"
  # the folders are read by several threads: 40 unreadable ones, 40 whole lines
  P="$TMP/dupes/par"; for i in $(seq 40); do mkdir -p "$P/d$i/sub"; echo "same" > "$P/d$i/sub/f"; mkdir "$P/d$i/locked"; chmod 000 "$P/d$i/locked"; done
  got=$("$D" -q -j 0 "$P" 2>&1 >/dev/null); rc=$?
  n=$(grep -cE "^dupes: $P/d[0-9]+/locked: Permission denied$" <<< "$got"); m=$(wc -l <<< "$got")
  a=$("$D" -j 1 "$P" 2>/dev/null); b=$("$D" -j 0 "$P" 2>/dev/null)
  chmod -R 700 "$P"
  [[ $rc -eq 1 && $n -eq 40 && $m -eq 40 && "$a" == "$b" && "$a" == "40 identical files"*"39 extra copies"* ]] \
    && ok "dupes: folders read by all threads (40 unreadable: 40 whole error lines; same report as -j 1)" || bad "dupes parallel walk" "rc=$rc n=$n m=$m $(head -3 <<< "$got")"
fi
got=$("$D" -k 2>&1); rc=$?; [[ $rc -eq 2 && "$got" == "dupes: option -k needs a value"$'\n'"usage: dupes"* ]] && ok "dupes: a bad option gives the reason and the usage, exit 2" || bad "dupes usage" "rc=$rc $got"
got=$("$D" -D -L . 2>&1); rc=$?; [[ $rc -eq 2 && "$got" == "dupes: -D, -i and -L do not mix"* ]] && ok "dupes: -D with -L is refused" || bad "dupes -D -L" "rc=$rc $got"
got=$("$D" --yes . 2>&1); rc=$?; [[ $rc -eq 2 && "$got" == *"need -D, -i or -L"* ]] && ok "dupes: --yes without -D/-L/-i is refused" || bad "dupes --yes alone" "rc=$rc $got"
got=$("$D" -h); rc=$?; [[ $rc -eq 0 && "$got" == *"-K, --prefer=DIR"* && "$got" == *"--dry-run"* ]] && ok "dupes -h: the help, exit 0" || bad "dupes -h" "rc=$rc"
got=$("$D" --empty --quiet --min-size=0 --depth=9 --jobs 2 --hash=sha256 "$T"); [[ "$got" == "3 groups"* ]] && ok "dupes: long option names (--empty --quiet --min-size= --depth= --jobs --hash=)" || bad "dupes long options" "$got"
got=$("$D" -m 12q "$T" 2>&1); rc=$?; [[ $rc -eq 2 ]] && ok "dupes: a bad size is refused" || bad "dupes -m" "rc=$rc"
# removing copies
out=$( { for s in $(seq 1 20); do echo "$s delete"; echo "$s link"; done; } | TMPDIR="$TMP/dupes" xargs -P "$(nproc)" -L 1 sh -c 'python3 -I tests/dupes/model.py "$0" $1 $2' "$D" 2>&1)
[[ -z "$out" ]] && ok "dupes -D / -L match the model on 20 trees each (keep rule, every name of a copy, nothing else touched)" \
  || bad "dupes -D/-L model" "$(head -20 <<< "$out")"
# the test folder from apps/dupes/make-testdir.py: report and plan, exactly
python3 -I apps/dupes/make-testdir.py "$TMP/dupes/td" >/dev/null
got=$(cd "$TMP/dupes/td" && "$D"); [[ "$got" == "$(cat tests/dupes/testdir_report.expected)" ]] && ok "dupes: the report on the test folder" || bad "dupes testdir report" "$(diff <(echo "$got") tests/dupes/testdir_report.expected)"
sum1=$(cd "$TMP/dupes/td" && find . -type f -exec sha256sum {} + | sort)
got=$(cd "$TMP/dupes/td" && "$D" -D -K Backup -k newest --dry-run); sum2=$(cd "$TMP/dupes/td" && find . -type f -exec sha256sum {} + | sort)
[[ "$got" == "$(cat tests/dupes/testdir_plan.expected)" && "$sum1" == "$sum2" ]] && ok "dupes --dry-run: the plan (-K, -k newest), nothing changed" || bad "dupes dry run" "$(diff <(echo "$got") tests/dupes/testdir_plan.expected)"
got=$(cd "$TMP/dupes/td" && setsid "$D" -D < /dev/null 2>&1); sum3=$(cd "$TMP/dupes/td" && find . -type f -exec sha256sum {} + | sort)
[[ "$got" == *"no terminal to ask"*"Nothing was changed." && "$sum1" == "$sum3" ]] && ok "dupes -D without a terminal and without --yes changes nothing" || bad "dupes no terminal" "$got"
out=$(timeout 60 python3 -I tests/dupes/race.py "$D" apps/dupes/make-testdir.py "$TMP/dupes/race" 2>&1)
[[ $? -eq 0 ]] && ok "dupes -D: files changed while it asks are left alone (bytes, a new file, the kept file); the rest is done" || bad "dupes race" "$out"
got=$("$D" -D -p . 2>&1); rc=$?; [[ $rc -eq 2 ]] && ok "dupes: -D with -p is refused" || bad "dupes -D -p" "rc=$rc"
# the full-screen chooser (-i), through tmux
if command -v tmux >/dev/null; then
  while IFS= read -r line; do
    case "$line" in
      "ok "*)   ok "dupes ${line#ok }" ;;
      "FAIL "*) bad "dupes ${line#FAIL }" ;;
      *)        echo "        $line" ;;
    esac
  done < <(tests/dupes/ui_check.sh "$D" "$ROOT/apps/dupes/make-testdir.py" "$TMP/dupes/ui" 2>&1)
else
  skp "dupes -i" "no tmux"
fi
