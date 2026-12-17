---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# dir_walk

Walk a whole directory tree: call a function of yours for the starting path and for every file and directory below it, depth first (like `find`, or C's `nftw`). With `WALK_POST` it calls once more for each directory after everything in it (post-order, for totals or for deleting), and each call can hand a value of its own to the calls of everything inside its directory.

## Syntax
```nasm
dir_walk PATH, CALLBACK, CONTEXT
dir_walk PATH, CALLBACK, CONTEXT, FLAGS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | where to start: a directory (or any path) | label, register, `qword [mem]`, `"literal"` |
| `CALLBACK` | address of your function (a [[proc]] works) | label, register |
| `CONTEXT` | any 64-bit value, passed to every call: usually the address of your own data | label, register, immediate, `qword [mem]` |
| `FLAGS` | 0 (left out), or `WALK_POST`: also call for each directory after what is in it | immediate, register, `qword [mem]` |

The callback is called as `CALLBACK(path, type, depth, context, entry)`, with the C calling convention: `rdi` = the path (NUL-terminated), `rsi` = type, `rdx` = depth, `rcx` = `CONTEXT`, `r8` = the walk entry (below; a callback that does not need it just ignores it). It must keep rbx, rbp and r12–r15 (a `proc` with `uses` does) and return one of:

| Return | Meaning |
|---|---|
| `WALK_CONTINUE` (0) | go on (and into this path if it is a directory) |
| `WALK_SKIP` (1) | do not go into this directory |
| `WALK_STOP` (2) | stop the whole walk now |

- `path` is `PATH` itself at depth 0, then `PATH/name`, `PATH/dir/name` ... (one `/` between parts). It is valid only during the call: copy it to keep it.
- `type` is a `DT_*` constant: `DT_REG`, `DT_DIR`, `DT_LNK` ... (see [[File and IO Constants#Directory entry types]]).
- `type` < 0 reports an **error** as `-errno`; `path` is then the directory it concerns: `-EACCES` (cannot be read: you also got that directory before with `DT_DIR`), `-ENOENT` (`PATH` does not exist), `-ENAMETOOLONG` (an entry of this directory would make a path of `PATH_MAX` bytes or more; it is left out), `-ELOOP` (more than `NK_WALK_MAX_DEPTH` levels down; it is not entered). Return `WALK_CONTINUE` to go on or `WALK_STOP` to give up.
- `depth` is 0 for `PATH`, 1 for what is directly in it, and so on.

### The walk entry
`entry` points to an `NkWalkEntry` (defined in dir.inc), valid during the call:

| Field | What it holds |
|---|---|
| `.path` | the path (the first argument) |
| `.name` | its last part, to use with `.dirfd`: `fstatat(dirfd, name, ...)`, `openat`, `unlinkat` without looking the whole path up again. For `PATH` itself: `PATH` |
| `.dirfd` | the directory the walk has open that `.name` is in (`AT_FDCWD` for `PATH`) |
| `.depth`, `.type` | the second and third arguments |
| `.parent` | what the call for the directory this entry is in stored in its `.data` (0 for `PATH`) |
| `.data` | 0. A directory's call may store any value here (a pointer to its node in your tree, a counter ...): every entry inside it gets it as `.parent`, and the directory's own error and after calls get it back in `.data` |
| `.after` | 1 in an after call (`WALK_POST`), else 0 |

With `WALK_POST`, every directory whose call returned `WALK_CONTINUE` gets **exactly one after call**, when everything in it has been reported (and after any error reading it): same path, name, dirfd, depth, parent and data, `type` = `DT_DIR`, `.after` = 1. Its result is ignored, except `WALK_STOP`. After `WALK_STOP` no more calls come, after calls included.

## Result
- `rax` = 0 when everything was walked, 1 if the callback returned `WALK_STOP`.
- `rdx` = the number of errors reported to the callback (0 = everything could be read).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; dir_walk.asm - count what is in a tree, leaving out .git directories
%include "dir.inc"
%include "file.inc"
%include "fmt.inc"

struc Count                             ; what the callback adds up
  .dirs:  resq 1
  .files: resq 1
  .deep:  resq 1                        ; the deepest level seen
endstruc

section .bss
count: resb Count_size

section .text
global _start

; called for every path: (path, type, depth, context) -> WALK_*
proc tally, path, type, depth, ctx
    uses rbx
    mov rbx, [ctx]                      ; our Count
    .if qword [type] < 0                ; an error: type = -errno
        eprint "cannot read %s\n", qword [path]
        return WALK_CONTINUE
    .endif
    mov rax, [depth]
    .if rax > [rbx + Count.deep]
        mov [rbx + Count.deep], rax
    .endif
    .if qword [type] == DT_DIR
        path_base qword [path]
        str_eq rax, ".git"
        .if rax
            return WALK_SKIP            ; do not go into it
        .endif
        inc qword [rbx + Count.dirs]
    .else
        inc qword [rbx + Count.files]
    .endif
    return WALK_CONTINUE
endproc

_start:
    sys_mkdir "/tmp/nk_walk", 0700o     ; /tmp/nk_walk/a/b/c, files, a .git
    sys_mkdir "/tmp/nk_walk/a", 0700o
    sys_mkdir "/tmp/nk_walk/a/b", 0700o
    sys_mkdir "/tmp/nk_walk/a/b/c", 0700o
    sys_mkdir "/tmp/nk_walk/.git", 0700o
    write_file "/tmp/nk_walk/top.txt", count, 1
    write_file "/tmp/nk_walk/a/b/c/deep.txt", count, 1
    write_file "/tmp/nk_walk/.git/config", count, 1

    dir_walk "/tmp/nk_walk", tally, count
    mov rbx, rdx                        ; errors reported
    print "%d directories, %d files, deepest level %d, %d errors\n", \
          qword [count + Count.dirs], qword [count + Count.files], \
          qword [count + Count.deep], rbx

    sys_unlink "/tmp/nk_walk/top.txt"
    sys_unlink "/tmp/nk_walk/a/b/c/deep.txt"
    sys_unlink "/tmp/nk_walk/.git/config"
    sys_rmdir "/tmp/nk_walk/a/b/c"
    sys_rmdir "/tmp/nk_walk/a/b"
    sys_rmdir "/tmp/nk_walk/a"
    sys_rmdir "/tmp/nk_walk/.git"
    sys_rmdir "/tmp/nk_walk"
    sys_exit 0
```
```text
4 directories, 2 files, deepest level 4, 0 errors
```

`dutree` adds up the bytes in and below every directory (like `du`, apparent sizes, links not followed), using the entry: a directory's call makes a counter and stores its address in `.data`; every entry adds its own size to its directory's counter, found in `.parent`; the directory's after call prints its total and adds it to its parent's. No path is ever parsed or looked up, and the `fstatat` is relative to the directory the walk has open.

```nasm
; dutree.asm - the bytes in and below every directory (dir_walk, WALK_POST)
;   dutree [DIR]
%include "dir.inc"
%include "fmt.inc"
%include "args.inc"
%include "heap.inc"

%define STAT_BYTES 144                  ; struct stat (for `local`)

section .text
global _start

; sizes(path, type, depth, context, entry) - every entry adds its size to
; its directory's counter (entry.parent); a directory makes its own counter
; (entry.data); its after call prints the total and adds it to its parent's
proc sizes, path, type, depth, ctx, ent
    uses rbx, r12
    local st:STAT_BYTES
    mov rbx, [ent]                      ; the NkWalkEntry
    .if qword [type] < 0                ; could not read a directory
        eprint "dutree: %s: ", qword [path]
        mov rax, [type]
        eprint_errno
        eprint "\n"
        return WALK_CONTINUE
    .endif
    .if qword [rbx + NkWalkEntry.after] != 0    ; all below it is counted
        mov r12, [rbx + NkWalkEntry.data]
        print "%d\t%s\n", qword [r12], qword [path]
        mov rax, [r12]
        mov rcx, [rbx + NkWalkEntry.parent]
        .if rcx != 0                    ; (the top has no parent)
            add [rcx], rax
        .endif
        mem_free r12
        return WALK_CONTINUE
    .endif
    ; the size: fstatat relative to the directory the walk has open
    lea r12, [st]
    sys_fstatat qword [rbx + NkWalkEntry.dirfd], qword [rbx + NkWalkEntry.name], r12, AT_SYMLINK_NOFOLLOW
    xor ecx, ecx
    .if rax == 0
        mov rcx, [r12 + Stat.st_size]
    .endif
    .if qword [type] == DT_DIR
        mov r12, rcx
        mem_alloc 8                     ; its counter: its own size so far
        mov [rax], r12
        mov [rbx + NkWalkEntry.data], rax
    .else
        mov rax, [rbx + NkWalkEntry.parent]
        .if rax != 0
            add [rax], rcx
        .endif
    .endif
    return WALK_CONTINUE
endproc

_start:
    args_init
    arg 1
    .if rax == 0
        lea rax, [dot]
    .endif
    dir_walk rax, sizes, 0, WALK_POST
    .if rdx != 0                        ; errors
        quit 1
    .endif
    quit 0

section .rodata
dot: db ".", 0
```
```text
$ dutree editor
6954	editor/lite-xl/colors
171934	editor/lite-xl/nasmkit
241213	editor/lite-xl
245309	editor
$ dutree /nonexistent
dutree: /nonexistent: No such file or directory
```
Each directory comes after its subdirectories, as the after calls do; the totals are those of `find DIR -printf '%s\n'` added up below each directory.

## Notes
- **A directory comes before what is in it** (pre-order), so `WALK_SKIP` can keep the walk out of it (`.git`, `build`, or everything below a depth limit, as [[Application - ff|ff]]'s `-maxdepth` does).
- **After calls** (`WALK_POST`) come in post-order: a directory's after call follows everything below it, including the after calls of its subdirectories, and since the walk is depth first, a directory's calls and everything below them form one unbroken block. A skipped directory gets no after call; one that could not be read gets its error call, then its after call. [[remove_tree]] deletes with them.
- **Parent data instead of path lookups:** a program that builds a tree in memory stores each directory's node in `.data` and finds the parent node of every entry in `.parent` (as [[Application - nkdu|nkdu]] does), instead of keeping a map from paths to nodes. Free what you stored in the after call, or keep it.
- **Symbolic links are reported (`DT_LNK`), never followed**, so a link loop (`ln -s . loop`) cannot trap the walk. The start `PATH` is not followed either, unless it ends in `/` (`dir_walk "link/"` walks what the link points to), the same as `find`.
- **The order inside a directory is the file system's**, as with `find`. Collect and sort if you need another one.
- **The callback runs with `rsp` 16-byte aligned**, so it may call C functions directly; a `proc` callback can use [[ccall]].
- **The context pointer** replaces global variables: give the address of a `struc` holding counters, options or results (as in the example), and the callback finds it in its fourth argument.
- **Limits:** paths up to `PATH_MAX` − 1 (4095) bytes; deeper or longer parts of a tree are reported (see above) and left out, the rest is walked. Up to `NK_WALK_MAX_DEPTH` (512) levels: each level keeps one directory open, and the usual limit is 1024 open files.
- **Changing the tree during the walk:** deleting or adding files in a directory already being read may or may not be seen. Deleting what the callback was just given is fine (a directory then reports `-ENOENT`).
- `dir_walk` is reentrant: a callback can start another `dir_walk`.

## Under the hood
```nasm
    push PATH
    push CALLBACK
    push CONTEXT
    push FLAGS                          ; 0 when left out
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    call nk_dir_walk_ex
```
[[nk_dir_walk]] (`nk_dir_walk_ex` with flags) keeps the current path in a `PATH_MAX` buffer on its stack, `fstatat`s the start (`AT_SYMLINK_NOFOLLOW`) and calls the callback for it. For each directory it goes down into, it opens it **by name relative to its parent's descriptor** (`openat` with `O_NOFOLLOW`, so a directory swapped for a link meanwhile is not followed), reads it with [[dir_next]]'s routine, appends `/name` to the path for each entry and cuts it back afterwards. One 32 KiB read buffer per level is allocated once and reused for every directory at that level, so walking `/usr` costs no heap work per directory. The entries of a directory share one `NkWalkEntry` in that level's stack frame, whose `.dirfd` is the directory's descriptor and whose `.name` points into the path buffer.

## See also
- [[dir_open]], [[dir_next]]: one directory at a time
- [[path_base]], [[glob_match]], [[file_size]]: things a callback often needs
- [[remove_tree]]: `rm -r`, built on the after calls
- [[dir_walk_parallel]]: the same on several threads
- [[proc]]: writing the callback
- [[Recipe - Walk a Directory Tree]], [[Application - ff]]
- [[dir.inc]]
