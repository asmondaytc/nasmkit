---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# dir_walk

Walk a whole directory tree: call a function of yours for the starting path and for every file and directory below it, depth first (like `find`, or C's `nftw`).

## Syntax
```nasm
dir_walk PATH, CALLBACK, CONTEXT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | where to start: a directory (or any path) | label, register, `qword [mem]`, `"literal"` |
| `CALLBACK` | address of your function (a [[proc]] works) | label, register |
| `CONTEXT` | any 64-bit value, passed to every call: usually the address of your own data | label, register, immediate, `qword [mem]` |

The callback is called as `CALLBACK(path, type, depth, context)`, with the C calling convention: `rdi` = the path (NUL-terminated), `rsi` = type, `rdx` = depth, `rcx` = `CONTEXT`. It must keep rbx, rbp and r12–r15 (a `proc` with `uses` does) and return one of:

| Return | Meaning |
|---|---|
| `WALK_CONTINUE` (0) | go on (and into this path if it is a directory) |
| `WALK_SKIP` (1) | do not go into this directory |
| `WALK_STOP` (2) | stop the whole walk now |

- `path` is `PATH` itself at depth 0, then `PATH/name`, `PATH/dir/name` ... (one `/` between parts). It is valid only during the call: copy it to keep it.
- `type` is a `DT_*` constant: `DT_REG`, `DT_DIR`, `DT_LNK` ... (see [[File and IO Constants#Directory entry types]]).
- `type` < 0 reports an **error** as `-errno`; `path` is then the directory it concerns: `-EACCES` (cannot be read: you also got that directory before with `DT_DIR`), `-ENOENT` (`PATH` does not exist), `-ENAMETOOLONG` (an entry of this directory would make a path of `PATH_MAX` bytes or more; it is left out), `-ELOOP` (more than `NK_WALK_MAX_DEPTH` levels down; it is not entered). Return `WALK_CONTINUE` to go on or `WALK_STOP` to give up.
- `depth` is 0 for `PATH`, 1 for what is directly in it, and so on.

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

## Notes
- **A directory comes before what is in it** (pre-order), so `WALK_SKIP` can keep the walk out of it (`.git`, `build`, or everything below a depth limit, as [[Application - ff|ff]]'s `-maxdepth` does).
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
    pop rdx
    pop rsi
    pop rdi
    call nk_dir_walk
```
[[nk_dir_walk]] keeps the current path in a `PATH_MAX` buffer on its stack, `fstatat`s the start (`AT_SYMLINK_NOFOLLOW`) and calls the callback for it. For each directory it goes down into, it opens it **by name relative to its parent's descriptor** (`openat` with `O_NOFOLLOW`, so a directory swapped for a link meanwhile is not followed), reads it with [[dir_next]]'s routine, appends `/name` to the path for each entry and cuts it back afterwards. One 32 KiB read buffer per level is allocated once and reused for every directory at that level, so walking `/usr` costs no heap work per directory.

## See also
- [[dir_open]], [[dir_next]]: one directory at a time
- [[path_base]], [[glob_match]], [[file_size]]: things a callback often needs
- [[proc]]: writing the callback
- [[Recipe - Walk a Directory Tree]], [[Application - ff]]
- [[dir.inc]]
