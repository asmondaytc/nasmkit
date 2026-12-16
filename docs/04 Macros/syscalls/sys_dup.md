---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_dup

Make a second file descriptor that refers to the same open file. The new descriptor is the lowest free number.

**Syscall:** number 32 (`SYS_dup`) · `man 2 dup` · `int dup(int oldfd);`

## Syntax
```nasm
sys_dup OLDFD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `OLDFD` | descriptor to copy | register, immediate, `qword [mem]` |

## Result
- `rax` = the new descriptor.
- `rax` = `-errno` on failure: `-EBADF` (9, `OLDFD` not open), `-EMFILE` (24, too many open files). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_dup STDOUT
    or_die "dup"
    mov rbx, rax                ; rbx = new descriptor, same open file
    print_lit "new fd: "
    print_udec rbx
    print_nl
    sys_write rbx, msg, msg_len ; goes to stdout too
    sys_close rbx
    sys_exit 0

section .rodata
msg: db "written through the copy", 10
msg_len equ $ - msg
```
```text
new fd: 3
written through the copy
```

## Notes
- **Both descriptors share one open file:** the same file position and status flags (`O_NONBLOCK`, `O_APPEND`). Reading through one moves the position for the other. Only the close-on-exec flag is separate, and it is off on the copy.
- The underlying file stays open until **every** copy is closed. This matters for pipes: a stray copy of the write end stops the reader from ever seeing end of file.
- To place the copy on a specific number (for redirection), use [[sys_dup2]].

## Under the hood
```nasm
    ; sys_dup STDOUT  expands to:
    sys SYS_dup, 1
```

## See also
- [[sys_dup2]]: copy onto a chosen number
- [[sys_close]]
- [[sys_pipe]], [[sys_fork]], [[sys_execve]]
