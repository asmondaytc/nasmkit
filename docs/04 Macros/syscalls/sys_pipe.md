---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_pipe

Create a pipe: a one-way channel with a read end and a write end, each a file descriptor. Bytes written to one end come out of the other in order. Used to connect processes.

**Syscall:** number 22 (`SYS_pipe`) · `man 2 pipe` · `int pipe(int pipefd[2]);`

## Syntax
```nasm
sys_pipe FDS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FDS` | address of **two 32-bit integers** (8 bytes): `resd 2` or `dd 0, 0` | label, register |

## Result
- `rax` = 0. `[FDS]` = the read end, `[FDS + 4]` = the write end.
- `rax` = `-errno` on failure: `-EMFILE` (24, too many open files), `-ENFILE` (23, system limit), `-EFAULT` (14, bad address). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
Send a message through a pipe within one process:

```nasm
%include "io.inc"

section .bss
fds: resd 2                     ; int fds[2]: two 32-bit descriptors
buf: resb 64

section .text
global _start
_start:
    sys_pipe fds
    or_die "pipe"
    mov r12d, [fds]             ; read end   (32-bit load zero-extends)
    mov r13d, [fds + 4]         ; write end

    sys_write r13, msg, msg_len
    sys_close r13               ; no more writers: reader will see EOF

    sys_read r12, buf, 64
    mov rbx, rax
    print_lit "got "
    print_udec rbx
    print_lit " bytes: "
    sys_write STDOUT, buf, rbx

    sys_read r12, buf, 64       ; second read: 0 = EOF
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "next read: "
    print_sdec r15
    print_nl
    sys_exit 0

section .rodata
msg: db "through the pipe", 10
msg_len equ $ - msg
```
```text
got 17 bytes: through the pipe
next read: 0
```

## Notes
- **The descriptors are `int`, 32 bits each.** Reserve `resd 2`, not `resq 2`. Load them with a 32-bit move (`mov r12d, [fds]`), which zero-extends into the full register. `[fds + 4]` is the write end, not `[fds + 8]`.
- **Index 0 reads, index 1 writes.** Mixing them up gives `-EBADF` on the read or write.
- **End of file needs every write end closed.** A reader gets 0 only after all copies of the write end are closed, including the ones a [[sys_fork]] duplicated. Forgetting one makes the reader wait forever.
- **Writing to a pipe with no readers** raises `SIGPIPE`, which kills the program by default. If the signal is ignored, the write returns `-EPIPE` instead.
- A pipe buffers 64 KiB by default. A writer blocks when the buffer is full until the reader catches up, so one process writing and then reading large amounts through the same pipe can deadlock.
- For close-on-exec or non-blocking ends, use [[sys_pipe2]].

## Under the hood
```nasm
    ; sys_pipe fds  expands to:
    sys SYS_pipe, fds
```

## See also
- [[sys_pipe2]]: with flags
- [[sys_fork]], [[sys_dup2]], [[sys_execve]]: connect a pipe to another program
- [[sys_read]], [[sys_write]], [[sys_close]]
- [[Recipe - Run Another Program]]
