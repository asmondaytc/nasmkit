---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_fsync

Wait until everything written to a file has reached the storage device, data and metadata.

**Syscall:** number 74 (`SYS_fsync`) · `man 2 fsync` · `int fsync(int fd);`

## Syntax
```nasm
sys_fsync FD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open descriptor of a file or directory | register, immediate, `qword [mem]` |

## Result
- `rax` = 0 once the data is on the device.
- `rax` = `-errno`: `-EIO` (5, the write to the device failed), `-ENOSPC` (28), `-EBADF` (9), `-EINVAL` (22, pipes, sockets and other things that cannot be synced). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
Sync a file you wrote; a pipe cannot be synced:

```nasm
%include "io.inc"

cstr path, "/tmp/nk_fsync_demo.txt"

section .bss
pfd: resd 2

section .text
global _start
_start:
    sys_open path, O_WRONLY | O_CREAT | O_TRUNC, 0600o
    or_die "open"
    mov rbx, rax
    sys_write rbx, "important", 9
    sys_fsync rbx                   ; wait until it is on the disk
    mov r15, rax
    print_lit "fsync file: "
    print_sdec r15
    print_nl
    sys_close rbx
    sys_unlink path
    sys_pipe pfd
    mov ebx, [pfd]
    sys_fsync rbx                   ; a pipe cannot be synced
    mov r15, rax
    print_lit "fsync pipe: "
    print_sdec r15
    print_lit "  (-EINVAL)", 10
    sys_exit 0
```
```text
fsync file: 0
fsync pipe: -22  (-EINVAL)
```

## Notes
- **A finished write is not yet on disk.** [[sys_write]] only copies the data to the kernel's cache; a power failure can still lose it. Call `fsync` before telling anyone the data is safe.
- **It is slow** (milliseconds on SSDs, more on disks). Sync once after a batch of writes, not after each.
- **An `-EIO` here may be the only report** of a failed earlier write. Check the result.
- After creating or renaming a file, also fsync the directory (open it with `O_RDONLY | O_DIRECTORY`) to make the new name durable.

## Under the hood
```nasm
    ; sys_fsync rbx  expands to:
    sys SYS_fsync, rbx
```

## See also
- [[sys_write]], [[sys_close]]
- [[sys_ftruncate]]
- [[sys_rename]]
