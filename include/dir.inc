; =============================================================================
;  dir.inc - directories, directory trees, paths, file name patterns (nasmkit)
; =============================================================================
;  Runtime in libnasmkit.a, system calls only (no libc). Macros clobber rax,
;  rcx, rdx, rsi, rdi, r8-r11 (like other library calls). Paths are
;  NUL-terminated; errors come back as -errno in rax (test with jerr).
;  Includes str.inc (and io.inc, proc.inc).
;
;  Reading one directory
;    dir_open PATH            rax = handle, or -errno
;    dir_open_at DIRFD, NAME  the same, NAME relative to an open directory
;    dir_next H               rax = name of the next entry (NUL-terminated,
;                             valid until the next dir_next/dir_close), 0 at
;                             the end, -errno on a read error;
;                             rdx = its type (DT_REG, DT_DIR, DT_LNK ...;
;                             looked up with fstatat if the file system does
;                             not say). "." and ".." are skipped.
;    dir_close H              close the directory, free the handle
;    The directory's fd is at [H + NkDir.fd] (for openat, fstatat ...).
;
;  Walking a tree (depth first, the directory before what is in it)
;    dir_walk PATH, CALLBACK, CONTEXT [, FLAGS]
;        calls  CALLBACK(path, type, depth, context, entry)  (C ABI: rdi,
;        rsi, rdx, rcx, r8; a proc works; a callback may ignore entry) for
;        PATH itself (depth 0) and for everything below it. type = DT_* or,
;        for an error, -errno (the path is then the directory that could
;        not be read). The callback returns WALK_CONTINUE, WALK_SKIP (do
;        not go into this directory) or WALK_STOP. Symbolic links are
;        reported, never followed. Paths longer than PATH_MAX-1 bytes:
;        -ENAMETOOLONG; directories more than NK_WALK_MAX_DEPTH levels
;        down: -ELOOP.
;        entry = an NkWalkEntry (below): the same values, plus the name,
;        the open directory it is in (fstatat(dirfd, name, ...)), what the
;        parent directory's call stored in its .data, and .data to store a
;        value for this directory's entries.
;        FLAGS: WALK_POST = also call once more for each directory the walk
;        went into, after everything in it (entry.after = 1).
;        Result: rax = 0 (all walked) or 1 (stopped by the callback),
;        rdx = number of errors reported.
;
;  Walking a tree on several threads
;    dir_walk_parallel PATH, CALLBACK, CONTEXT [, THREADS [, FLAGS]]
;        the same callback, entry, flags, results and errors as dir_walk,
;        but the directories are read by THREADS threads at once (0 or
;        left out: one per CPU), so the CALLBACK runs on several threads at
;        the same time: it must be thread-safe (lock what it shares; see
;        thread.inc). The order is not fixed: a directory is still
;        reported before what is in it (and with WALK_POST its after call
;        comes when all below it is done, on any thread), but not depth
;        first. A directory's .data is stored before its entries are
;        queued, so their calls see it without a lock. The path is valid
;        only during the call. WALK_STOP stops all threads soon (a few
;        more entries can still be reported).
;
;  Removing a tree
;    remove_tree PATH [, FLAGS]
;        delete PATH and everything below it, like rm -r: never follows a
;        symbolic link (a link is removed, not what it points to; trailing
;        slashes of PATH are ignored), each directory opened relative to
;        its parent with O_NOFOLLOW, each entry removed with unlinkat
;        relative to its directory. Refuses "", "/" (any path of only
;        slashes) and a last part "." or "..": -EINVAL. Goes on after a
;        failure. FLAGS: REMOVE_XDEV = never enter a directory on another
;        file system (it stays: -EXDEV).
;        rax = 0 (all removed) or -errno of the first failure; rdx = how
;        many entries could not be removed.
;
;  Paths (pure string work, no system calls)
;    path_join DST, A, B, SIZE  DST = A "/" B with exactly one slash between
;                               (none if A is empty); rax = length of the
;                               full result: >= SIZE means it was cut
;    path_base S              rax = pointer to the last component in S
;                             (after the last '/'; "" if S ends in '/')
;    path_dir DST, S, SIZE    DST = everything before the last component,
;                             without trailing slashes (like Python's
;                             os.path.dirname: "a/b" -> "a", "a" -> "",
;                             "/a" -> "/"); rax = its length (>= SIZE: cut)
;    path_ext S               rax = pointer to the extension (".gz" in
;                             "a.tar.gz") or to the NUL if there is none;
;                             a leading dot (".bashrc") is not an extension
;
;  Files (fstatat)
;    file_type PATH           rax = DT_* type of PATH itself (a symbolic
;                             link is DT_LNK), or -errno
;    file_size PATH           rax = size in bytes (follows links), or -errno
;    is_dir PATH              rax = 1 if PATH is a directory (or a link to
;                             one), else 0
;
;  Patterns
;    glob_match PATTERN, S    rax = 1 if S matches the shell pattern:
;                             * any text, ? one byte, [abc] [a-z] [!a] [^a]
;                             one byte of a set, \x the character x.
;                             Like fnmatch(PATTERN, S, 0): '*' also matches
;                             '/' and leading dots; bytes, not UTF-8.
; =============================================================================

%ifndef NASMKIT_DIR_INC
%define NASMKIT_DIR_INC

%include "syscalls.inc"
%include "io.inc"                ; jerr, or_die, fail, quit, strlen ...
%include "str.inc"               ; str_copy, str_eq ... come along
%include "proc.inc"              ; proc, .if, .while ... come along

; entry types (d_type of getdents64; the same as (st_mode >> 12) & 15)
%define DT_UNKNOWN       0
%define DT_FIFO          1
%define DT_CHR           2
%define DT_DIR           4
%define DT_BLK           6
%define DT_REG           8
%define DT_LNK          10
%define DT_SOCK         12

%ifndef O_NOFOLLOW
%define O_NOFOLLOW  0x20000      ; open: fail with ELOOP on a symbolic link
%endif
%ifndef PATH_MAX
%define PATH_MAX        4096     ; longest path the kernel accepts, with NUL
%endif

; dir_walk callback results
%define WALK_CONTINUE    0
%define WALK_SKIP        1
%define WALK_STOP        2
%define NK_WALK_MAX_DEPTH 512   ; one open directory per level
; dir_walk / dir_walk_parallel FLAGS
%define WALK_POST        1      ; an after call for every directory entered
; remove_tree FLAGS
%define REMOVE_XDEV      1      ; do not cross into other file systems

; what the 5th callback argument points to (valid only during the call)
struc NkWalkEntry
  .path:   resq 1       ; the path (the same as the 1st argument)
  .name:   resq 1       ; its last part, for *at calls with .dirfd (the
                        ;   top, and dir_walk_parallel's after calls: the
                        ;   whole path)
  .dirfd:  resq 1       ; the open directory .name is in (or AT_FDCWD)
  .depth:  resq 1       ; 0 = the top
  .type:   resq 1       ; DT_* or -errno (the 2nd argument)
  .parent: resq 1       ; what the parent directory's call stored in .data
                        ;   (0 for the top)
  .data:   resq 1       ; 0; a directory's call may store a value here: it
                        ;   is .parent of everything in it, and .data again
                        ;   in its error and after calls
  .after:  resq 1       ; 1 in the after call (WALK_POST), else 0
endstruc

%define NK_DIR_BUFSZ   32768    ; getdents64 buffer in each handle

struc NkDir
  .fd:  resq 1
  .pos: resq 1          ; next record in buf
  .len: resq 1          ; valid bytes in buf
  .buf: resb NK_DIR_BUFSZ
endstruc

%ifndef NASMKIT_BUILDING_LIB
extern nk_dir_open, nk_dir_open_at, nk_dir_next, nk_dir_close, nk_dir_walk
extern nk_dir_walk_ex, nk_dir_walk_parallel, nk_dir_walk_parallel_ex
extern nk_remove_tree
extern nk_path_join, nk_path_base, nk_path_dir, nk_path_ext
extern nk_file_type, nk_file_size, nk_is_dir, nk_glob_match
%endif

%macro dir_open 1.nolist
  __nk_load_c %1
  call nk_dir_open
%endmacro
%macro dir_open_at 2.nolist
  __nk_load_c %1, %2
  call nk_dir_open_at
%endmacro
%macro dir_next 1.nolist
  __nk_load_c %1
  call nk_dir_next
%endmacro
%macro dir_close 1.nolist
  __nk_load_c %1
  call nk_dir_close
%endmacro
%macro dir_walk 3-4.nolist 0
  __nk_load_c %1, %2, %3, %4
  call nk_dir_walk_ex
%endmacro
%macro dir_walk_parallel 3-5.nolist 0, 0
  __nk_load_c %1, %2, %3, %4, %5
  call nk_dir_walk_parallel_ex
%endmacro
%macro remove_tree 1-2.nolist 0
  __nk_load_c %1, %2
  call nk_remove_tree
%endmacro
%macro path_join 4.nolist
  __nk_load_c %1, %2, %3, %4
  call nk_path_join
%endmacro
%macro path_base 1.nolist
  __nk_load_c %1
  call nk_path_base
%endmacro
%macro path_dir 3.nolist
  __nk_load_c %1, %2, %3
  call nk_path_dir
%endmacro
%macro path_ext 1.nolist
  __nk_load_c %1
  call nk_path_ext
%endmacro
%macro file_type 1.nolist
  __nk_load_c %1
  call nk_file_type
%endmacro
%macro file_size 1.nolist
  __nk_load_c %1
  call nk_file_size
%endmacro
%macro is_dir 1.nolist
  __nk_load_c %1
  call nk_is_dir
%endmacro
%macro glob_match 2.nolist
  __nk_load_c %1, %2
  call nk_glob_match
%endmacro

%endif ; NASMKIT_DIR_INC
