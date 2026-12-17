---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# dir_next

The next entry of a directory opened with [[dir_open]]: `rax` = its name, `rdx` = its type; `rax` = 0 at the end (C's `readdir`).

## Syntax
```nasm
dir_next H
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | handle from [[dir_open]] or [[dir_open_at]] | register, `qword [mem]` |

## Result
- `rax` = address of the entry's name, NUL-terminated (only the name, not a path); `rdx` = its type: `DT_REG`, `DT_DIR`, `DT_LNK`, `DT_FIFO`, `DT_SOCK`, `DT_CHR`, `DT_BLK` (see [[File and IO Constants#Directory entry types]]).
- `rax` = 0: no more entries.
- `rax` = `-errno`: reading the directory failed (rare: `-EIO`, or `-ENOENT` if the directory was deleted while open).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; dir_next.asm - how many bytes the regular files in a directory hold
%include "dir.inc"
%include "file.inc"
%include "fmt.inc"

cstr demo, "/tmp/nk_dir_next_demo"

section .bss
st: resb Stat_size

section .text
global _start
_start:
    sys_mkdir demo, 0700o
    write_file "/tmp/nk_dir_next_demo/five", demo, 5
    write_file "/tmp/nk_dir_next_demo/ten", demo, 10
    write_file "/tmp/nk_dir_next_demo/empty", demo, 0
    sys_mkdir "/tmp/nk_dir_next_demo/sub", 0700o

    dir_open demo
    or_die "dir_open"
    mov rbx, rax
    xor r12d, r12d                      ; files
    xor r13d, r13d                      ; bytes
.next:
    dir_next rbx
    test rax, rax
    jz .end
    or_die "dir_next"                   ; a read error: -errno
    cmp rdx, DT_REG
    jne .next                           ; only regular files
    ; the name is relative to the directory: stat it through the handle's fd
    sys_fstatat qword [rbx + NkDir.fd], rax, st, AT_SYMLINK_NOFOLLOW
    or_die "fstatat"
    inc r12
    add r13, [st + Stat.st_size]
    jmp .next
.end:
    dir_close rbx
    print "%d files, %d bytes\n", r12, r13

    sys_unlink "/tmp/nk_dir_next_demo/five"
    sys_unlink "/tmp/nk_dir_next_demo/ten"
    sys_unlink "/tmp/nk_dir_next_demo/empty"
    sys_rmdir "/tmp/nk_dir_next_demo/sub"
    sys_rmdir demo
    sys_exit 0
```
```text
3 files, 15 bytes
```

## Notes
- **`.` and `..` are skipped**, so every entry is something real.
- **The name lives in the handle's buffer** and is valid until the next `dir_next` or [[dir_close]] on the same handle. Copy it ([[str_copy]], [[path_join]]) to keep it.
- **Keep `rdx` safe at once**: the next macro or print overwrites it (move it to rbx or r12–r15, as in the example).
- **The order is the file system's**, not alphabetical, and not stable over time. Collect the names and sort them if order matters.
- **The type is never `DT_UNKNOWN` in practice:** most file systems put it in the directory; for those that do not, `dir_next` asks with `fstatat` (it is `DT_UNKNOWN` only if the entry vanished meanwhile).
- A symbolic link is reported as `DT_LNK`, whatever it points to. Use [[is_dir]] or [[file_type]] on the joined path, or `sys_fstatat` without `AT_SYMLINK_NOFOLLOW`, to look through it.
- Entries added or removed while you read may or may not be seen; each entry that stays is returned exactly once.

## Under the hood
```nasm
    push H
    pop rdi
    call nk_dir_next
```
[[nk_dir_next]] reads up to 32 KiB of `linux_dirent64` records with `getdents64` into the handle's buffer and hands them out one per call (`d_reclen` steps from record to record), reading again when the buffer is used up. A name is `d_name` (record + 19) in place; the type is `d_type` (record + 18).

## See also
- [[dir_open]], [[dir_close]], [[dir_walk]]
- [[sys_getdents64]]: the raw records
- [[dir.inc]], [[Recipe - Walk a Directory Tree]]
