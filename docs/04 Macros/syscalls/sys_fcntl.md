---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_fcntl

Read or change properties of an open file descriptor. The most common use is switching a descriptor to non-blocking mode.

**Syscall:** number 72 (`SYS_fcntl`) · `man 2 fcntl` · `int fcntl(int fd, int cmd, ... /* arg */);`

## Syntax
```nasm
sys_fcntl FD, CMD, ARG
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open descriptor | register, immediate, `qword [mem]` |
| `CMD` | what to do: `F_GETFL` (3) read the status flags, `F_SETFL` (4) set them; others below | immediate |
| `ARG` | the command's argument: the new flags for `F_SETFL`. **Required by the macro**: pass 0 when the command takes none | register, immediate |

Other commands (not defined in `syscalls.inc`; [[spawn.inc]] defines all but `F_DUPFD`): `F_DUPFD` 0, `F_GETFD` 1, `F_SETFD` 2 (the close-on-exec flag `FD_CLOEXEC` = 1), `F_DUPFD_CLOEXEC` 1030.

## Result
- `F_GETFL`: `rax` = the flags (`O_RDONLY`/`O_WRONLY`/`O_RDWR` plus `O_APPEND`, `O_NONBLOCK`, …).
- `F_SETFL`, `F_SETFD`: `rax` = 0.
- `rax` = `-errno` on failure: `-EBADF` (9), `-EINVAL` (22, unknown command). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Put stdin in non-blocking mode, try a read, then restore the flags:

```nasm
%include "io.inc"

section .bss
buf: resb 64

section .text
global _start
_start:
    sys_fcntl STDIN, F_GETFL, 0     ; read the current flags
    or_die "F_GETFL"
    mov rbx, rax
    or rax, O_NONBLOCK
    sys_fcntl STDIN, F_SETFL, rax   ; turn on non-blocking mode
    or_die "F_SETFL"

    sys_read STDIN, buf, 64         ; nothing there yet: does not wait
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "read returned "
    print_sdec r15
    print_nl

    sys_fcntl STDIN, F_SETFL, rbx   ; restore the original flags
    sys_exit 0
```
```sh
sleep 1 | ./build/sys_fcntl
```
```text
read returned -11
```
-11 is `-EAGAIN`: no data yet, and the read did not wait for it.

## Notes
- **Read, modify, write.** `F_SETFL` replaces all changeable flags, so get them with `F_GETFL` first and OR or AND in the bit you want, as the example does.
- `F_SETFL` can change only `O_APPEND`, `O_NONBLOCK`, `O_ASYNC`, `O_DIRECT` and `O_NOATIME`. The access mode and `O_CREAT`-style flags are ignored.
- **Status flags belong to the open file, not the descriptor number.** Stdin of a terminal program is often shared with the shell. Restore the original flags before exiting, or the shell may see a non-blocking terminal.
- Non-blocking reads return `-EAGAIN` instead of waiting. Combine them with [[sys_poll]] to wait efficiently.
- New descriptors can be made non-blocking directly: `O_NONBLOCK` in [[sys_open]] or [[sys_pipe2]].

## Under the hood
```nasm
    ; sys_fcntl STDIN, F_SETFL, rax  expands to:
    sys SYS_fcntl, 0, 4, rax
```

## See also
- [[sys_poll]]: wait for readiness
- [[sys_pipe2]]: pipes created non-blocking
- [[sys_ioctl]]: device-specific control
- [[File and IO Constants]]
