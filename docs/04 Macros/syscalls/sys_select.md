---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_select

Wait until one of several file descriptors is ready, using bit sets. The older interface to the same job as [[sys_poll]].

**Syscall:** number 23 (`SYS_select`) · `man 2 select` · `int select(int nfds, fd_set *readfds, fd_set *writefds, fd_set *exceptfds, struct timeval *timeout);`

## Syntax
```nasm
sys_select NFDS, READFDS, WRITEFDS, EXCEPTFDS, TIMEOUT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NFDS` | highest descriptor in any set **plus one** | register, immediate |
| `READFDS` | `fd_set` of descriptors to watch for reading, or 0 | label, register, 0 |
| `WRITEFDS` | `fd_set` to watch for writing, or 0 | label, register, 0 |
| `EXCEPTFDS` | `fd_set` for exceptional conditions (out-of-band data), or 0 | label, register, 0 |
| `TIMEOUT` | address of a `struct timeval` (seconds at 0, microseconds at 8); 0 = wait forever; a zeroed timeval = return at once | label, register, 0 |

### fd_set
An `fd_set` is a bit array of `FD_SETSIZE` (1024) bits, 128 bytes: bit `n` stands for descriptor `n`. With `bts`/`bt`/`btr` and a register bit number the CPU finds the right byte itself:

| C | nasm |
|---|---|
| `FD_ZERO(&s)` | clear 128 bytes (`resb FD_SETSIZE / 8` in `.bss` starts zeroed) |
| `FD_SET(fd, &s)` | `bts [s], rFD` |
| `FD_CLR(fd, &s)` | `btr [s], rFD` |
| `FD_ISSET(fd, &s)` | `bt [s], rFD` then `jc` / `setc` |

## Result
- `rax` > 0: the number of ready descriptors. The sets are **rewritten** to contain only the ready ones.
- `rax` = 0: the timeout expired; the sets are all cleared.
- `rax` = `-errno`: `-EBADF` (9, a closed descriptor in a set), `-EINTR` (4), `-EINVAL` (22, negative `NFDS` or bad timeout). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8
- **Preserves:** everything else

## Example
Wait 0.1 s on an empty pipe, then again after writing to it:

```nasm
%include "io.inc"

section .bss
pfd:   resd 2
rdset: resb FD_SETSIZE / 8          ; fd_set: 1024 bits
tv:    resq 2                       ; struct timeval

section .text
global _start
_start:
    sys_pipe pfd
    or_die "pipe"
    mov r12d, [pfd]                 ; read end

    ; 1. nothing written yet: wait at most 0.1 s
    bts [rdset], r12                ; FD_SET(read end)
    mov qword [tv], 0
    mov qword [tv + 8], 100000      ; 100 000 us
    lea r13, [r12 + 1]              ; nfds = highest fd + 1
    sys_select r13, rdset, 0, 0, tv
    mov r15, rax
    print_lit "empty pipe: "
    print_sdec r15
    print_nl

    ; 2. after a write the read end is ready
    mov r14d, [pfd + 4]
    sys_write r14, "x", 1
    bts [rdset], r12                ; select cleared the bit: set it again
    mov qword [tv], 0
    mov qword [tv + 8], 100000
    sys_select r13, rdset, 0, 0, tv
    mov r15, rax
    print_lit "after write: "
    print_sdec r15
    xor eax, eax
    bt [rdset], r12                 ; FD_ISSET(read end)
    setc al
    mov r15, rax
    print_lit ", read end in set: "
    print_udec r15
    print_nl
    sys_exit 0
```
```text
empty pipe: 0
after write: 1, read end in set: 1
```

## Notes
- **Set the bits again before every call.** select overwrites the sets with the result, and Linux also overwrites `TIMEOUT` with the time that was left.
- **Descriptors 1024 and above do not fit** in an `fd_set`. Use [[sys_poll]] or [[sys_epoll_wait]] for programs with many connections; they have no such limit and do not need the sets rebuilt.
- `bts [s], r12` with a register bit number addresses the whole bit string, not just the first 8 bytes; an immediate bit number would only reach bits 0-63 of the operand.
- A pipe whose write end is closed counts as readable (the read returns 0), as with [[sys_poll]].

## Under the hood
```nasm
    ; sys_select r13, rdset, 0, 0, tv  expands to:
    sys SYS_select, r13, rdset, 0, 0, tv
```

## See also
- [[sys_poll]]: the same job with an array of `struct pollfd`
- [[sys_epoll_create1]], [[sys_epoll_wait]]: for many descriptors
- [[sys_pipe]]
- [[Time and Poll Constants]]
