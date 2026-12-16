---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# file_type

What is at a path: `rax` = a `DT_*` type (`DT_REG`, `DT_DIR`, `DT_LNK` ...), or `-errno` if there is nothing (C: `lstat` and `S_IFMT`).

## Syntax
```nasm
file_type PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | address of the path | label, register, `qword [mem]`, `"literal"` |

## Result
- `rax` = `DT_REG` (8), `DT_DIR` (4), `DT_LNK` (10), `DT_FIFO` (1), `DT_SOCK` (12), `DT_CHR` (2) or `DT_BLK` (6): the same numbers [[dir_next]] and [[dir_walk]] give (see [[File and IO Constants#Directory entry types]]).
- `rax` = `-errno`: `-ENOENT` (nothing there), `-ENOTDIR` (a part of the path is not a directory), `-EACCES` (a directory on the way cannot be searched).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; file_type.asm - what kind of thing is at a path
%include "dir.inc"
%include "fmt.inc"

section .text
global _start

proc show, path
    file_type qword [path]
    .if rax < 0
        neg rax
        print "%-14s error %d\n", qword [path], rax
        return
    .endif
    lea rcx, [names + rax * 8]          ; DT_* is a small number: a table
    print "%-14s %s\n", qword [path], qword [rcx]
endproc

_start:
    invoke show, "/"
    invoke show, "/etc/passwd"
    invoke show, "/dev/null"
    invoke show, "/proc/self"
    invoke show, "/nonexistent"
    sys_exit 0

section .rodata
cstr t_unknown, "unknown"
cstr t_fifo, "fifo"
cstr t_chr, "character device"
cstr t_dir, "directory"
cstr t_blk, "block device"
cstr t_reg, "regular file"
cstr t_lnk, "symbolic link"
cstr t_sock, "socket"
names: dq t_unknown, t_fifo, t_chr, t_unknown, t_dir, t_unknown, t_blk, t_unknown
       dq t_reg, t_unknown, t_lnk, t_unknown, t_sock, t_unknown, t_unknown, t_unknown
```
```text
/              directory
/etc/passwd    regular file
/dev/null      character device
/proc/self     symbolic link
/nonexistent   error 2
```

## Notes
- **A symbolic link is reported as `DT_LNK`**, not as what it points to (`/proc/self` above). [[is_dir]] and [[file_size]] look through links.
- A dangling link (pointing nowhere) is still `DT_LNK`: the link itself exists.
- The `DT_*` numbers are small (0–12), so a table indexed by them is the easy way to name them, as in the example.

## Under the hood
```nasm
    push PATH
    pop rdi
    call nk_file_type
```
[[nk_file_type]] calls `newfstatat(AT_FDCWD, PATH, buffer, AT_SYMLINK_NOFOLLOW)` with a `struct stat` on its stack and returns `(st_mode >> 12) & 15`: the file-type bits of `st_mode` are exactly the `DT_*` number.

## See also
- [[is_dir]], [[file_size]]
- [[sys_fstatat]], [[sys_stat]]
- [[dir.inc]]
