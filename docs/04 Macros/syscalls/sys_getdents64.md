---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getdents64

Read the entries of an open directory: names, inode numbers and file types, several per call.

**Syscall:** number 217 (`SYS_getdents64`) · `man 2 getdents64` · `ssize_t getdents64(int fd, void *dirp, size_t count);`

## Syntax
```nasm
sys_getdents64 FD, BUF, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a directory opened with `O_RDONLY \| O_DIRECTORY` | register, `qword [mem]` |
| `BUF` | buffer for the records | label, register |
| `SIZE` | buffer size in bytes; 4096 or more is usual | register, immediate |

### struct linux_dirent64 (variable size)
| Offset | Size | Field |
|---|---|---|
| 0 | 8 | `d_ino`: inode number |
| 8 | 8 | `d_off`: position of the next entry (for [[sys_lseek]]; do not interpret) |
| 16 | 2 | `d_reclen`: size of this record in bytes; add it to reach the next |
| 18 | 1 | `d_type`: 8 regular file, 4 directory, 10 symbolic link, 1 FIFO, 12 socket, 2/6 device, 0 unknown |
| 19 | … | `d_name`: the name, NUL-terminated |

These offsets have no names in `syscalls.inc`.

## Result
- `rax` > 0: the number of bytes of records stored in `BUF`.
- `rax` = 0: no more entries.
- `rax` = `-errno`: `-ENOTDIR` (20), `-EBADF` (9), `-EINVAL` (22, buffer too small for the next record). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Make a directory with a file and a subdirectory and list it, marking directories with `/`:

```nasm
%include "io.inc"

cstr dir, "/tmp/nk_dents_demo"

section .bss
dents: resb 4096

section .text
global _start
_start:
    sys_mkdir dir, 0700o
    sys_open dir, O_RDONLY | O_DIRECTORY
    or_die "open dir"
    mov r12, rax                    ; r12 = directory fd
    sys_openat r12, "apple", O_WRONLY | O_CREAT, 0600o
    sys_close rax
    sys_mkdirat r12, "box", 0700o
.batch:
    sys_getdents64 r12, dents, 4096
    or_die "getdents64"
    test rax, rax
    jz .done                        ; 0 = no more entries
    mov r13, rax                    ; r13 = bytes filled
    xor r14d, r14d                  ; r14 = offset of the current entry
.entry:
    lea rbx, [dents + r14]
    movzx r15d, byte [rbx + 18]     ; d_type
    lea rax, [rbx + 19]             ; d_name, NUL-terminated
    print_cstr rax
    cmp r15d, 4                     ; DT_DIR
    jne .not_dir
    print_lit "/"
.not_dir:
    print_nl
    movzx eax, word [rbx + 16]      ; d_reclen: size of this entry
    add r14, rax
    cmp r14, r13
    jb .entry
    jmp .batch
.done:
    sys_unlinkat r12, "apple"
    sys_unlinkat r12, "box", AT_REMOVEDIR
    sys_close r12
    sys_rmdir dir
    sys_exit 0
```
```text
./
../
box/
apple
```

## Notes
- **Loop twice:** an inner loop over the records in the buffer (advance by `d_reclen`), an outer loop that calls again until it returns 0.
- **The order is the file system's**, not alphabetical; it differs between file systems and over time. Sort the names yourself if you need an order.
- `.` and `..` are listed too; skip them when walking a tree.
- `d_type` can be 0 (unknown) on some file systems; then use [[sys_fstatat]] on the name with `AT_SYMLINK_NOFOLLOW`.

## Under the hood
```nasm
    ; sys_getdents64 r12, dents, 4096  expands to:
    sys SYS_getdents64, r12, dents, 4096
```

## See also
- [[sys_open]], [[sys_openat]]: open the directory
- [[sys_fstatat]]: details of one entry
- [[sys_mkdirat]], [[sys_unlinkat]]
