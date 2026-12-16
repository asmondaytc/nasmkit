echo "== nkdu (disk usage browser)"
m=$(missing_lib apps/nkdu)
if [[ -n "$m" ]]; then
  skp "nkdu (builds and its checks)" "no $m"
else
if out=$(tools/nkbuild apps/nkdu 2>&1); then ok "nkdu builds"; else bad "nkdu builds" "$(tail -5 <<< "$out")"; fi
N="$ROOT/apps/nkdu/build/nkdu"
W="$TMP/nkdu"; mkdir -p "$W/model"
out=$(./tools/nklint apps/nkdu/src/*.asm 2>&1) && ok "nkdu: nklint finds nothing (registers and struct-field sizes)" || bad "nkdu nklint" "$out"
# the report against a Python model, 40 random trees (in parallel)
out=$(seq 1 40 | TMPDIR="$W/model" xargs -P "$(nproc)" -I{} python3 -I tests/nkdu/model.py "$N" {} 2>&1)
[[ -z "$out" ]] && ok "nkdu -o matches a Python model on 40 random trees (blocks and --apparent-size, sparse files, hard links once, symbolic links not followed, -s, -e, -a, -j, unreadable directories)" \
  || bad "nkdu model" "$(head -30 <<< "$out")"
# -x: mount points below /dev are left out (as Python sees them with lstat)
out=$(python3 -I - "$N" <<'PY'
import os, stat, subprocess, sys
top = os.stat("/dev").st_dev
want, mounts = set(), []
def walk(p):
    want.add(p)
    try: names = os.listdir(p)
    except OSError: return
    for n in names:
        q = p + "/" + n
        try: st = os.lstat(q)
        except OSError: continue
        if st.st_dev != top:
            if stat.S_ISDIR(st.st_mode): mounts.append(q)
            continue
        if stat.S_ISDIR(st.st_mode): walk(q)
walk("/dev")
if not mounts: print("skip"); sys.exit()
got = {l.split("\t", 2)[2] for l in subprocess.run([sys.argv[1], "-x", "-o", "-", "/dev"], capture_output=True, text=True).stdout.splitlines()}
alls = {l.split("\t", 2)[2] for l in subprocess.run([sys.argv[1], "-o", "-", "/dev"], capture_output=True, text=True).stdout.splitlines()}
if got != want: print("differs:", sorted(got ^ want)[:10])
elif not any(m in alls for m in mounts): print("without -x the mount points are missing too")
PY
)
if [[ "$out" == "skip" ]]; then skp "nkdu -x" "no mount point below /dev"
elif [[ -z "$out" ]]; then ok "nkdu -x: stays on one file system (the mount points below /dev are left out, and only with -x)"
else bad "nkdu -x" "$out"; fi
# errors and options
got=$("$N" -o - /nonexistent 2>&1); rc=$?
[[ $rc -eq 1 && "$got" == "nkdu: /nonexistent: No such file or directory" ]] && ok "nkdu: a missing directory: the reason, exit 1" || bad "nkdu missing" "rc=$rc $got"
echo x > "$W/afile"; got=$("$N" -o - "$W/afile" 2>&1); rc=$?
[[ $rc -eq 1 && "$got" == "nkdu: $W/afile: Not a directory" ]] && ok "nkdu: a file instead of a directory is refused, exit 1" || bad "nkdu file" "rc=$rc $got"
got=$("$N" -j 2>&1); rc=$?
[[ $rc -eq 2 && "$got" == "nkdu: option -j needs a value"$'\n'"usage: nkdu"* ]] && ok "nkdu: a bad option: the reason and the usage, exit 2" || bad "nkdu bad option" "rc=$rc $got"
got=$("$N" a b 2>&1); rc=$?; [[ $rc -eq 2 ]] && ok "nkdu: two directories are refused, exit 2" || bad "nkdu two dirs" "rc=$rc $got"
got=$("$N" -h); rc=$?; [[ $rc -eq 0 && "$got" == *"--apparent-size"* && "$got" == *"-e, --exclude=GLOB"* ]] && ok "nkdu -h: the help, exit 0" || bad "nkdu -h" "rc=$rc"
mkdir -p "$W/r/sub"; head -c 9000 /dev/urandom > "$W/r/sub/f"; ln -s "$W/r" "$W/rlink"
a=$("$N" -o - "$W/r" | cut -f1,2 | head -1); b=$("$N" -o - "$W/rlink" | head -1)
[[ "$b" == "$a"$'\t'"$W/rlink/" ]] && ok "nkdu: a link to a directory given as DIR is followed (only that one)" || bad "nkdu link top" "$a / $b"
got=$("$N" -o "$W/no/such/dir/out" "$W/r" 2>&1); rc=$?
[[ $rc -eq 1 && "$got" == "nkdu: $W/no/such/dir/out: No such file or directory" ]] && ok "nkdu -o: an unwritable report file: the reason, exit 1" || bad "nkdu -o unwritable" "rc=$rc $got"
"$N" -o "$W/report.tsv" "$W/r" && [[ "$(cut -f3 "$W/report.tsv")" == "$W/r"$'\n'"$W/r/sub" ]] && ok "nkdu -o FILE: the report in a file" || bad "nkdu -o FILE" "$(cat "$W/report.tsv")"

# the browser, through tmux
if ! command -v tmux >/dev/null; then
  skp "nkdu browser" "no tmux"
else
  U="$W/ui"; mkdir -p "$U/top/big/inner" "$U/top/small" "$U/top/empty"
  head -c 300000 /dev/urandom > "$U/top/big/inner/data"; head -c 100000 /dev/urandom > "$U/top/big/b1"
  head -c 30000 /dev/urandom > "$U/top/small/s1"; head -c 10000 /dev/urandom > "$U/top/note.txt"
  before=$("$N" -o - "$U/top" | head -1 | cut -f1)
  printf '%s\n' snap "keys: Enter" snap "keys: Left" attr "keys: s" snap "keys: g" snap "keys: g" snap \
    "keys: End" "keys: d" snap "keys: n" snap "keys: d" snap "keys: y" snap "keys: d y" snap \
    "resize: 40x10" "wait: 0.4" snap "resize: 100x30" "wait: 0.4" snap "keys: q" > "$K/nkdu"
  out=$(cd "$U" && "$ROOT/tests/tmux_screen.sh" "$K/nkdu" "$N" top)
  after=$("$N" -o - "$U/top" | head -1 | cut -f1)
  python3 -I - "$out" "$before" "$after" <<'PY' && ok "nkdu browser: biggest first, open, up (the directory left selected), sort by name, the graph styles, delete with y/N (refused on n; the files really gone, the totals updated), 40x10 and a resize, quit" || bad "nkdu browser" "$out"
import re, sys
s = sys.argv[1].split("----\n")
before, after = int(sys.argv[2]), int(sys.argv[3])
def human(n):
    if n < 1024: return f"{n} B"
    u, i = 1024, 0
    while u * 1024 <= n and i < 4: u *= 1024; i += 1
    t = (n * 10 + u // 2) // u
    return f"{t // 10}.{t % 10} {['KiB', 'MiB', 'GiB', 'TiB', 'PiB'][i]}"
def L(i): return s[i].rstrip("\n").split("\n")
def names(i): return [re.sub(r"^.{12}( *[0-9]+\.[0-9]% )?(\[[# ]*\] )?", "", l) for l in L(i)[2:-1] if l]
first, inbig, back, byname, pct, both, ask, refused, ask2, gone, gone2, small, large, rest = s
assert L(0)[0] == " top" and L(0)[1] == f" Total {human(before)}, 8 items  (by size)", L(0)[:2]
assert names(0) == ["big/", "small/", "note.txt", "empty/"], names(0)
assert L(0)[23].startswith(" ↑↓ move"), L(0)[23]
assert L(1)[0] == " top/big" and names(1) == ["inner/", "b1"], (L(1)[0], names(1))
assert re.search(r"\x1b\[7m.*big/", back), "big/ selected after going up"
assert "(by name)" in L(3)[1] and names(3) == ["big/", "empty/", "note.txt", "small/"], names(3)
assert re.match(r"^ +[0-9.]+ KiB +[0-9]+\.[0-9]% big/$", L(4)[2]), L(4)[2]
assert re.match(r"^ +[0-9.]+ KiB +[0-9]+\.[0-9]% \[#+ *\] big/$", L(5)[2]), L(5)[2]
assert L(6)[23].startswith(" Delete small/ and all in it (1 entry, "), L(6)[23]
assert L(7)[23] == " Not deleted." and "small/" in L(7)[5], L(7)
assert L(9)[23].startswith(" Deleted small: ") and "small/" not in s[9], L(9)[23]
assert L(10)[23].startswith(" Deleted note.txt: ") and names(10) == ["big/", "empty/"], (L(10)[23], names(10))
assert L(10)[1] == f" Total {human(after)}, 5 items  (by name)", (L(10)[1], human(after))
assert len(L(11)) == 10 and all(len(l) <= 40 for l in L(11)) and L(11)[9].startswith(" ↑↓ move"), L(11)
assert len(L(12)) <= 30 and names(12) == ["big/", "empty/"], L(12)
assert rest.strip() == "[exit 0]", rest
PY
  [[ ! -e "$U/top/small" && ! -e "$U/top/note.txt" && -f "$U/top/big/inner/data" && -d "$U/top/empty" && $after -lt $before ]] \
    && ok "nkdu browser: exactly the two entries deleted are gone from the disk" || bad "nkdu delete on disk" "$(find "$U/top")"
  if [[ $(id -u) -ne 0 ]]; then
    # an unreadable directory, and a delete that cannot remove everything
    P="$W/ui2"; mkdir -p "$P/top/x/locked" "$P/top/x/free" "$P/top/unread"
    head -c 50000 /dev/urandom > "$P/top/x/locked/f"; head -c 90000 /dev/urandom > "$P/top/x/free/g"; echo a > "$P/top/unread/z"
    chmod 555 "$P/top/x/locked"; chmod 000 "$P/top/unread"
    printf '%s\n' snap "keys: d y" snap "keys: Enter" snap "keys: Left End Enter" snap "keys: q" > "$K/nkdu2"
    out=$(cd "$P" && "$ROOT/tests/tmux_screen.sh" "$K/nkdu2" "$N" top)
    left=$(find "$P/top/x" | sort | tr '\n' ' ')
    chmod -R 700 "$P"
    python3 -I - "$out" <<'PY' && ok "nkdu browser: an unreadable directory marked '!', a delete that fails half-way says why and shows what is left, exit 1" || bad "nkdu browser errors" "$out"
import sys
s = sys.argv[1].split("----\n")
def L(i): return s[i].rstrip("\n").split("\n")
assert L(0)[3].startswith("!") and L(0)[3].endswith(" unread/"), L(0)
assert L(1)[23].startswith(" Could not delete all of x: Permission denied (1 not removed; "), L(1)[23]
assert L(2)[0] == " top/x" and [l.split()[-1] for l in L(2)[2:-1] if l.strip()] == ["locked/"], L(2)
assert L(3)[0] == " top/unread" and L(3)[2] == "  (could not be read)", L(3)
assert s[4].strip().endswith("[exit 1]") and "nkdu: top/unread: Permission denied" in s[4], s[4]
PY
    [[ "$left" == "$P/top/x $P/top/x/locked $P/top/x/locked/f " ]] && ok "nkdu delete: what could be removed is gone, the rest is still there" || bad "nkdu partial delete" "$left"
  fi
fi
fi
