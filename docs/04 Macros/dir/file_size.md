---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# file_size

The size of a file in bytes, without opening it: `rax` = size, or `-errno`.

## Syntax
```nasm
file_size PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | address of the path | label, register, `qword [mem]`, `"literal"` |

## Result
- `rax` = the size in bytes (`st_size`), or `-errno` (`-ENOENT`, `-EACCES`, `-ENOTDIR` ...).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; file_size.asm - the size of a file, without opening it
%include "dir.inc"
%include "file.inc"
%include "fmt.inc"

cstr text, "Hello, sizes!"
cstr path, "/tmp/nk_size_demo.txt"

section .text
global _start
_start:
    write_file path, text, text_len
    or_die "write_file"
    file_size path
    or_die "file_size"
    print "%s: %d bytes\n", path, rax
    sys_unlink path
    file_size path                      ; now it is gone
    .if rax < 0
        eprint_errno
        eprint "\n"
    .endif
    sys_exit 0
```
```text
/tmp/nk_size_demo.txt: 13 bytes
No such file or directory
```

## Notes
- **Links are followed:** the size of a link is the size of what it points to (a dangling link gives `-ENOENT`). For the size of the link itself use `sys_fstatat` with `AT_SYMLINK_NOFOLLOW`, as [[Application - ff|ff]] does for `-size`.
- The size of a directory is file-system bookkeeping (4096 on ext4), not the size of its contents: add up the files with [[dir_walk]] for that (see the program in [[dir.inc]]).
- Files in `/proc` report 0; read them with [[read_file]] to see what they hold.
- An error and a size are told apart by the sign: test with [[jerr]] or `.if rax < 0` (sizes are never negative).

## Under the hood
```nasm
    push PATH
    pop rdi
    call nk_file_size
```
[[nk_file_size]] calls `newfstatat(AT_FDCWD, PATH, buffer, 0)` and returns the qword at `st_size` (offset 48).

## See also
- [[file_type]], [[is_dir]]
- [[sys_stat]], [[read_file]]
- [[dir.inc]]
