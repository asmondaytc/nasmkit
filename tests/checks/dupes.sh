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
fi
got=$("$D" -k 2>&1); rc=$?; [[ $rc -eq 2 && "$got" == "usage: dupes"* ]] && ok "dupes: a bad option gives the usage, exit 2" || bad "dupes usage" "rc=$rc"
got=$("$D" -m 12q "$T" 2>&1); rc=$?; [[ $rc -eq 2 ]] && ok "dupes: a bad size is refused" || bad "dupes -m" "rc=$rc"
