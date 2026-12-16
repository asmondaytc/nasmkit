# dir.inc: the walk entry (NkWalkEntry: name, dirfd, parent data), WALK_POST
# and remove_tree. Sourced by tests/run.sh (helpers ok/bad/skp, $ROOT, $TMP).
echo "== tree walks with data, after calls, remove_tree (dir.inc)"
WT="$ROOT/tests/build/walktree_test"
D="$TMP/walktree"; mkdir -p "$D/model"

# 40 random trees, each walked 10 ways and then removed (in parallel)
out=$(seq 1 40 | xargs -P "$(nproc)" -I{} python3 -I tests/walktree_check.py "$WT" {} "$D/model" 2>&1)
chmod -R u+rwx "$D/model" 2>/dev/null
[[ -z "$out" ]] && ok "walk entry and WALK_POST = Python model on 40 random trees, dir_walk and dir_walk_parallel on 1/4/all threads (parent data of every entry, name + dirfd = the path's inode, data in error and after calls, after calls once per directory entered and after all below it, dir_walk depth first, WALK_SKIP; unreadable directories)" \
  || bad "walk entry / WALK_POST vs model" "$(head -20 <<< "$out")"
[[ -z "$out" ]] && ok "remove_tree = Python model on the same trees: all removed, or exactly what 000 and 555 directories keep, with -EACCES and the count; links to files and directories outside (and hard links) leave them untouched" \
  || bad "remove_tree vs model" "(see above)"

# errors and limits, with WALK_POST
mkdir "$D/many"; python3 -I -c "
import os,sys; os.chdir(sys.argv[1])
for i in range(600): os.mkdir('d'); os.chdir('d')" "$D/many"
for t in s 4; do
  out=$("$WT" walk "$D/many" $t 1 -)
  e=$(grep -c '^E ' <<< "$out"); a=$(grep -c '^A ' <<< "$out"); b=$(grep -c '^B ' <<< "$out")
  last=$(grep -n "^A 0 " <<< "$out" | cut -d: -f1); n=$(wc -l <<< "$out")
  [[ $e -eq 1 && $a -eq 513 && $b -eq 513 && $last -eq $((n - 1)) && "$out" == *"E 512 -40 "* ]] \
    && ok "WALK_POST ($t): 600 levels: ELOOP at level 512, then an after call for each of the 513 directories, the top's last" \
    || bad "WALK_POST depth limit ($t)" "E=$e A=$a B=$b last=$last n=$n"
  out=$("$WT" walk "$D/missing" $t 1 -)
  [[ "$out" == "E 0 -2 $D/missing"$'\t'"$D/missing"$'\t'"diff"$'\t-\t-\n'"result 0 errors 1" ]] \
    && ok "WALK_POST ($t): a missing start: one error call, no after call" || bad "WALK_POST missing ($t)" "$out"
done
echo hi > "$D/file"
out=$("$WT" walk "$D/file" 4 1 -)
[[ "$out" == "B 0 8 $D/file"$'\t'"$D/file"$'\tsame\t-\t-\n'"result 0 errors 0" ]] && ok "WALK_POST: a file as the start: no after call" || bad "WALK_POST file" "$out"

# remove_tree: the start
"$WT" rm "$D/missing" | grep -qx -- "-2 1" && ok "remove_tree: a missing PATH: -ENOENT" || bad "remove_tree missing"
out=$("$WT" rm "$D/file"); [[ "$out" == "0 0" && ! -e "$D/file" ]] && ok "remove_tree: a file" || bad "remove_tree file" "$out"
mkdir -p "$D/target/in"; echo t > "$D/target/in/f"; ln -s "$D/target" "$D/link"
out=$("$WT" rm "$D/link//"); [[ "$out" == "0 0" && ! -L "$D/link" && -f "$D/target/in/f" ]] \
  && ok "remove_tree: a link to a directory, with trailing slashes: the link goes, not what it points to" || bad "remove_tree link/" "$out"
for p in "" "$D/target/." "$D/target/in/.." "$D/target/in/../"; do
  out=$("$WT" rm "$p"); [[ "$out" == "-22 0" ]] || { bad "remove_tree refuses '$p'" "$out"; continue; }
done
[[ -f "$D/target/in/f" ]] && ok "remove_tree refuses \"\", a last part . or .. (-EINVAL, nothing removed)" || bad "remove_tree . and .."
# a chain longer than PATH_MAX: what fits is removed, the rest reported
python3 -I -c "
import os,sys; os.chdir(sys.argv[1]); os.mkdir('deep'); os.chdir('deep')
for i in range(30): os.mkdir('x' * 200); os.chdir('x' * 200)
open('f', 'w').close()" "$D"
out=$("$WT" rm "$D/deep"); [[ "$out" == "-36 1" && -d "$D/deep" ]] && ok "remove_tree: paths past PATH_MAX: -ENAMETOOLONG, that part stays" || bad "remove_tree deep" "$out"
rm -rf "$D/deep"

# "/" and the file system boundary: in a user and mount namespace, where
# "/" is a scratch directory and a tmpfs can be mounted
if unshare -rm true 2>/dev/null; then
  R="$D/root"; mkdir -p "$R/bin" "$R/keep/sub"; cp "$WT" "$R/bin/"; echo k > "$R/keep/sub/f"
  out=$(for p in / // /. /keep/.. ..; do unshare -r --root="$R" --wd=/keep/sub /bin/walktree_test rm "$p"; done | tr '\n' ' ')
  [[ "$out" == "-22 0 -22 0 -22 0 -22 0 -22 0 " && -f "$R/keep/sub/f" && -f "$R/bin/walktree_test" ]] \
    && ok "remove_tree refuses /, //, /., /keep/.. and .. (tried with / a scratch directory, in a namespace): nothing removed" || bad "remove_tree /" "$out"
  X="$D/x"; mkdir -p "$X/t/a/mnt" "$X/t/b"; echo 1 > "$X/t/b/f"
  out=$(unshare -rm sh -c 'mount -t tmpfs none "$1/t/a/mnt" && echo m > "$1/t/a/mnt/f" && "$2" rm "$1/t" xdev && find "$1/t" | sort' - "$X" "$WT")
  [[ "$out" == "-18 1"$'\n'"$X/t"$'\n'"$X/t/a"$'\n'"$X/t/a/mnt"$'\n'"$X/t/a/mnt/f" ]] \
    && ok "remove_tree REMOVE_XDEV: a mount point is not entered (-EXDEV, 1), it and the directories above it stay, the rest goes" || bad "remove_tree xdev" "$out"
  mkdir -p "$X/t/b"; echo 1 > "$X/t/b/f"
  out=$(unshare -rm sh -c 'mount -t tmpfs none "$1/t/a/mnt" && echo m > "$1/t/a/mnt/f" && "$2" rm "$1/t" && find "$1/t" | sort' - "$X" "$WT")
  [[ "$out" == "-16 1"$'\n'"$X/t"$'\n'"$X/t/a"$'\n'"$X/t/a/mnt" ]] \
    && ok "remove_tree without REMOVE_XDEV: empties the mounted file system too (the mount point itself: -EBUSY)" || bad "remove_tree no xdev" "$out"
else
  skp "remove_tree refuses / and stays on one file system" "no user namespaces (unshare -rm)"
fi
