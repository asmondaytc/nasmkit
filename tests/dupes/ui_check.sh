#!/usr/bin/env bash
# tests/dupes/ui_check.sh DUPES MAKE_TESTDIR SCRATCH - drive dupes -i through
# tmux on fresh copies of the test folder; prints one "ok NAME" or
# "FAIL NAME" line per check, with details after a failure
D=$1; MK=$2; W=$3
TS="$(cd "$(dirname "$0")/.." && pwd)/tmux_screen.sh"
mkdir -p "$W"
fresh() { rm -rf "$W/td"; python3 -I "$MK" "$W/td" >/dev/null; }
snapsum() { (cd "$W/td" && find . -type f -exec sha256sum {} + | sort); }
say() { if [[ $2 == 0 ]]; then echo "ok $1"; else echo "FAIL $1"; [[ -n "${3:-}" ]] && echo "$3"; fi; }
gone() { [[ ! -e "$W/td/$1" ]]; }
here() { [[ -e "$W/td/$1" ]]; }

# 1. mark, rule, the last copy kept, plan, yes, the files
fresh
printf 'snap\nkeys: Right\nkeys: Down d\nsnap\nkeys: Right\nkeys: a\nsnap\nkeys: Up Up d\nkeys: Down d\nsnap\nkeys: q\nwait: 0.5\ntext: yes\nkeys: Enter\nwait: 0.5\n' > "$W/k1"
out=$(cd "$W/td" && "$TS" "$W/k1" "$D" -i)
ok=1
[[ "$out" == *" dupes   group 1 of 5   2 identical files, 1.1 MiB each"* ]] || ok=0
[[ "$out" == *"> keep    ./Downloads/01 Song.flac"* && "$out" == *"also named ./Music/Favourites/01 Song.flac"* ]] || ok=0
[[ "$out" == *"> DELETE  ./Photos/2024/IMG_0412.jpg"* && "$out" == *"Marked: 1 to delete, 0 to link, about 293.0 KiB freed"* ]] || ok=0
[[ "$out" == *"Marked by the rule: one copy kept, the others to delete."* ]] || ok=0
[[ "$out" == *"At least one copy of each group is kept"* ]] || ok=0
[[ "$out" == *"Plan: delete 2 files (2 names), freeing 468.8 KiB."*"Deleted 2 files (2 names), freed 468.8 KiB."*"[exit 0]"* ]] || ok=0
gone "Photos/2024/IMG_0412.jpg" && gone "Backup/Photos/2024/IMG_0413.jpg" && here "Backup/Photos/2024/IMG_0412.jpg" \
  && here "Photos/phone/IMG_0412 (1).jpg" && here "Photos/2024/IMG_0413.jpg" && here "Downloads/01 Song.flac" || ok=0
say "-i: marking, the rule, the last copy always kept, plan, yes, exactly those files deleted" $((1-ok)) "$out"

# 2. link one copy: afterwards the two names are one file
fresh
printf 'keys: l\nkeys: q\nwait: 0.5\ntext: yes\nkeys: Enter\nwait: 0.5\n' > "$W/k2"
out=$(cd "$W/td" && "$TS" "$W/k2" "$D" -i)
i1=$(stat -c %i "$W/td/Downloads/01 Song.flac"); i2=$(stat -c %i "$W/td/Music/Album/01 Song.flac")
[[ "$out" == *"  link    ./Downloads/01 Song.flac"* && "$out" == *"Replaced 1 files with hard links"* && "$i1" == "$i2" ]]
say "-i: l links a copy to the copy kept" $? "$out"

# 3. deleting a file deletes its other names too
fresh
printf 'keys: Down d\nkeys: q\nwait: 0.5\ntext: yes\nkeys: Enter\nwait: 0.5\n' > "$W/k3"
out=$(cd "$W/td" && "$TS" "$W/k3" "$D" -i)
[[ "$out" == *"  delete  ./Music/Favourites/01 Song.flac (another name of the file above)"* ]] && gone "Music/Album/01 Song.flac" \
  && gone "Music/Favourites/01 Song.flac" && here "Downloads/01 Song.flac"
say "-i: deleting a hard-linked file removes all its names" $? "$out"

# 4. A marks every group; --dry-run then changes nothing
fresh; before=$(snapsum)
printf 'keys: A\nsnap\nkeys: q\nwait: 0.5\n' > "$W/k4"
out=$(cd "$W/td" && "$TS" "$W/k4" "$D" -i --dry-run)
[[ "$out" == *"Marked: 7 to delete, 0 to link"* && "$out" == *"Plan: delete 7 files"*"Dry run: nothing was changed."* && "$(snapsum)" == "$before" ]]
say "-i: A marks every group by the rule; --dry-run changes nothing" $? "$out"

# 5. Esc cancels
fresh; before=$(snapsum)
printf 'keys: A\nkeys: Escape\nwait: 0.5\n' > "$W/k5"
out=$(cd "$W/td" && "$TS" "$W/k5" "$D" -i)
[[ "$out" == *"Nothing was changed."* && "$(snapsum)" == "$before" ]]
say "-i: Esc cancels everything" $? "$out"

# 6. a narrow window: long paths cut from the left with an ellipsis, no line wraps
fresh
printf 'resize: 34x12\nwait: 0.3\nkeys: Right\nsnap\nkeys: Escape\n' > "$W/k6"
out=$(cd "$W/td" && "$TS" "$W/k6" "$D" -i)
screen=$(sed -n '1,/^----$/p' <<< "$out" | head -n -1)
long=$(python3 -I -c 'import sys; [print(l) for l in sys.stdin.buffer.read().decode().split("\n") if len(l) > 34]' <<< "$screen")
[[ "$screen" == *"…"* && -z "$long" ]]
say "-i: a 34-column window: long paths shortened with an ellipsis, nothing wider" $? "$screen"

# 7. no terminal
fresh; before=$(snapsum)
out=$(cd "$W/td" && setsid "$D" -i < /dev/null 2>&1)
[[ "$out" == *"-i needs a terminal"* && "$(snapsum)" == "$before" ]]
say "-i without a terminal: refused, nothing changed" $? "$out"
