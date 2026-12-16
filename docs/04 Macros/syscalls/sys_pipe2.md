---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_pipe2

Create a pipe, like [[sys_pipe]], with flags applied to both ends at once: non-blocking and/or close-on-exec.

**Syscall:** number 293 (`SYS_pipe2`) · `man 2 pipe2` · `int pipe2(int pipefd[2], int flags);`

## Syntax
```nasm
sys_pipe2 FDS, FLAGS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FDS` | address of two 32-bit integers (`resd 2`) | label, register |
| `FLAGS` | 0, or an OR of `O_NONBLOCK` (0x800) and `O_CLOEXEC` (0x80000) | immediate, register |

## Result
- `rax` = 0. `[FDS]` = read end, `[FDS + 4]` = write end.
- `rax` = `-errno` on failure: `-EINVAL` (22, unknown flag), `-EMFILE` (24), `-ENFILE` (23), `-EFAULT` (14). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .bss
fds: resd 2
buf: resb 16

section .text
global _start
_start:
    sys_pipe2 fds, O_NONBLOCK|O_CLOEXEC
    or_die "pipe2"
    mov r12d, [fds]
    sys_read r12, buf, 16       ; empty pipe, non-blocking
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "read on empty pipe: "
    print_sdec r15
    print_lit "  (-EAGAIN)", 10
    sys_exit 0
```
```text
read on empty pipe: -11  (-EAGAIN)
```

## Notes
- `sys_pipe2 fds, 0` is the same as [[sys_pipe]].
- **`O_CLOEXEC`** closes the descriptors automatically in [[sys_execve]]. Use it for pipes the new program should not inherit; a leaked write end can stop a reader from ever getting end of file.
- **`O_NONBLOCK`**: reading an empty pipe returns `-EAGAIN` and writing to a full one returns `-EAGAIN`, instead of waiting. Use [[sys_poll]] to wait.
- Same layout rules as [[sys_pipe]]: two 32-bit descriptors, load them with `mov r12d, [fds]`.

## Under the hood
```nasm
    ; sys_pipe2 fds, O_NONBLOCK|O_CLOEXEC  expands to:
    sys SYS_pipe2, fds, 0x80800
```

## See also
- [[sys_pipe]]
- [[sys_fcntl]]: change `O_NONBLOCK` later
- [[sys_poll]]
- [[File and IO Constants]]
