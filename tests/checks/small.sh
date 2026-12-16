# small.sh - the small helpers: struc Stat and stat_type (syscalls.inc),
# local NAME:Struc_size (proc.inc), errno_str and is_tty (io.inc),
# fmt_size (fmt.inc) and buf_size (buf.inc), thread.inc in a main program
# (sourced by run.sh)
echo "== small helpers (Stat, struc-sized locals, errno_str, is_tty, fmt_size)"

T=tests/build/small_test
if [[ -x $T ]]; then
  # fmt_size / buf_size against Python
  check "fmt_size and buf_size = Python on 10000 sizes (every size to 3000, unit boundaries 1023/1024/1048575 ..., every rounding step, 2^64-1, random; seed 1)" \
    python3 -I tests/small_model.py "$ROOT/$T" 1
  check "fmt_size and buf_size = Python (seed 2)" python3 -I tests/small_model.py "$ROOT/$T" 2

  # struc Stat against C's struct stat
  out=$($T stat 2>&1)
  if command -v cc >/dev/null; then
    mkdir -p "$TMP/small"
    cat > "$TMP/small/st.c" <<'EOF'
#include <stdio.h>
#include <stddef.h>
#include <sys/stat.h>
#define F(n, f) printf(n " %zu\n", offsetof(struct stat, f));
int main(void) {
  F("st_dev", st_dev) F("st_ino", st_ino) F("st_nlink", st_nlink) F("st_mode", st_mode)
  F("st_uid", st_uid) F("st_gid", st_gid) printf("pad0 %zu\n", offsetof(struct stat, st_gid) + 4);
  F("st_rdev", st_rdev) F("st_size", st_size) F("st_blksize", st_blksize) F("st_blocks", st_blocks)
  F("st_atime", st_atim.tv_sec) F("st_atime_nsec", st_atim.tv_nsec) F("st_mtime", st_mtim.tv_sec)
  F("st_mtime_nsec", st_mtim.tv_nsec) F("st_ctime", st_ctim.tv_sec) F("st_ctime_nsec", st_ctim.tv_nsec)
  printf("unused %zu\n", offsetof(struct stat, st_ctim) + sizeof(struct timespec));
  printf("size %zu\n", sizeof(struct stat));
  /* field sizes: each field ends where the next begins */
  struct stat s;
  printf("sizes %zu %zu %zu %zu %zu %zu %zu %zu %zu %zu\n", sizeof s.st_dev, sizeof s.st_ino, sizeof s.st_nlink,
         sizeof s.st_mode, sizeof s.st_uid, sizeof s.st_gid, sizeof s.st_rdev, sizeof s.st_size,
         sizeof s.st_blksize, sizeof s.st_blocks);
  printf("old %zu %zu %zu\n", sizeof(struct stat), offsetof(struct stat, st_mode), offsetof(struct stat, st_size));
  printf("ifmt %o %o %o %o %o %o %o %o\n", S_IFMT, S_IFREG, S_IFDIR, S_IFLNK, S_IFIFO, S_IFSOCK, S_IFCHR, S_IFBLK);
  return 0;
}
EOF
    if cc -o "$TMP/small/st" "$TMP/small/st.c" 2>"$TMP/small/cc.err"; then
      want=$("$TMP/small/st" | grep -v '^sizes')
      # the sizes C gives must be the gaps between the asm offsets
      csizes=$("$TMP/small/st" | grep '^sizes' | cut -d' ' -f2-)
      asizes=$(awk '$1 ~ /^(st_dev|st_ino|st_nlink|st_mode|st_uid|st_gid|pad0|st_rdev|st_size|st_blksize|st_blocks|st_atime)$/ { o[n++] = $2 }
                    END { for (i = 0; i < n - 1; i++) if (i != 6) printf "%s%d", (c++ ? " " : ""), o[i+1] - o[i]; print "" }' <<< "$out")
      [[ "$out" == "$want"$'\nexe size ok' && "$csizes" == "$asizes" ]] \
        && ok "struc Stat = C's struct stat: every offset, every field size, Stat_size 144; STAT_SIZE, st_mode, st_size, S_IF* agree" \
        || bad "struc Stat vs C" "$(diff <(echo "$out") <(echo "$want"; echo "exe size ok")) sizes C=[$csizes] asm=[$asizes]"
    else
      skp "struc Stat vs C" "the C compiler failed: $(head -2 "$TMP/small/cc.err")"
    fi
  else
    skp "struc Stat vs C" "no C compiler (cc)"
  fi

  # stat_type on every kind of file we can make
  D="$TMP/small/types"; mkdir -p "$D/dir"; echo x > "$D/file"; ln -s file "$D/link"; mkfifo "$D/fifo"
  python3 -I -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$D/sock" 2>/dev/null
  got=$($T types "$D/file" "$D/dir" "$D/link" "$D/fifo" /dev/null "$D/sock" "$D/none" 2>&1)
  want="$D/file reg
$D/dir dir
$D/link lnk
$D/fifo fifo
/dev/null chr
$D/sock sock
$D/none error"
  [[ "$got" == "$want" ]] && ok "stat_type: file, directory, symbolic link (not followed), FIFO, character device, socket; = S_IFMT bits" \
    || bad "stat_type" "$(diff <(echo "$want") <(echo "$got"))"

  # errno_str
  got=$($T errno 2>&1)
  want="-ENOENT: No such file or directory
ENOENT: No such file or directory
-EACCES: Permission denied
0: Unknown error
9999: Unknown error
-9999: Unknown error
open: No such file or directory"
  [[ "$got" == "$want" ]] && ok "errno_str: -errno and errno, unknown numbers, a system call's result" || bad "errno_str" "$(diff <(echo "$want") <(echo "$got"))"

  # is_tty: nothing a terminal, then fds 0-2 on a terminal (fd 99 closed)
  got=$($T tty </dev/null 2>/dev/null)
  [[ "$got" == "0 0 0 0" ]] && ok "is_tty: /dev/null, a pipe, a closed fd are not terminals" || bad "is_tty without a terminal" "$got"
  if command -v script >/dev/null; then
    got=$(script -qfec "$T tty" /dev/null </dev/null | tr -d '\r')
    [[ "$got" == "1 1 1 0" ]] && ok "is_tty: stdin, stdout, stderr on a terminal are" || bad "is_tty on a terminal" "$got"
  else
    skp "is_tty on a terminal" "no script(1)"
  fi

  # local NAME:Struc_size, strucs defined after the proc
  got=$($T locals 2>&1)
  want="-8 -48 -56 -144 -176 -184 -192 -208 -240 | 0
-8 -48 -56 -144 -176 -184 -192 -208 -240 | 0"
  [[ "$got" == "$want" ]] && ok "local with struc sizes (forward references, Item_size * 2, + 1) = the same sizes as numbers: offsets, 16-byte alignment, the whole frame usable" \
    || bad "struc-sized locals" "$(diff <(echo "$want") <(echo "$got"))"

  out=$($T abi 2>&1)
  [[ "$out" == "abi: 6 calls, 0 failures" ]] && ok "fmt_size, buf_size, is_tty, errno_str keep rbx, rbp, r12-r15" || bad "small ABI" "$out"
else
  bad "small_test was built"
fi

# an undefined struc size in local is an assembly error, naming the symbol
mkdir -p "$TMP/small"
cat > "$TMP/small/undef.asm" <<'EOF'
%include "io.inc"
proc f
    local st:Nope_size
    lea rax, [st]
endproc
global _start
_start:
    sys_exit 0
EOF
out=$(tools/nkbuild "$TMP/small/undef.asm" 2>&1); rc=$?
[[ $rc != 0 && "$out" == *"Nope_size"*"not defined"* ]] && ok "local x:Undefined_size: an error that names the symbol" || bad "local with an undefined size" "rc=$rc $out"

# thread.inc in a libc program: parallel_for, thread_start/join, kit code in
# the threads, C in the main thread
M=tests/build/small_main_test
if [[ -x $M ]]; then
  good=0
  for i in 1 2 3; do
    out=$(timeout 60 $M 2>&1)
    [[ "$out" == *"sum ok, heap ok, buffers ok, thread ok"* && "$out" == *"C says before"* && "$out" == *"C says after"* ]] && good=$((good + 1))
  done
  [[ $good == 3 ]] && ok "thread.inc in a main (libc) program: parallel_for on all CPUs (heap, sprint, atomics, a mutex) and thread_start/join, printf and malloc in the main thread (3 runs)" \
    || bad "threads in a main program" "$out"
else
  bad "small_main_test was built"
fi
