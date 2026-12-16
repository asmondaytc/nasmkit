---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_dup2

Make descriptor `NEWFD` refer to the same open file as `OLDFD`, closing whatever `NEWFD` was before. This is how shells redirect stdin, stdout and stderr.

**Syscall:** number 33 (`SYS_dup2`) · `man 2 dup2` · `int dup2(int oldfd, int newfd);`

## Syntax
```nasm
sys_dup2 OLDFD, NEWFD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `OLDFD` | descriptor to copy | register, immediate, `qword [mem]` |
| `NEWFD` | number the copy should get (`STDIN`, `STDOUT`, `STDERR`, …) | register, immediate |

## Result
- `rax` = `NEWFD`.
- `rax` = `-errno` on failure: `-EBADF` (9, `OLDFD` not open, or `NEWFD` out of range), `-EBUSY` (16, a race with open in another thread), `-EINTR` (4). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Send everything printed to stdout into a file:

```nasm
%include "io.inc"

section .rodata
path: db "out.log", 0

section .text
global _start
_start:
    sys_open path, O_WRONLY|O_CREAT|O_TRUNC, 0o644
    or_die "open"
    mov rbx, rax
    sys_dup2 rbx, STDOUT        ; fd 1 now refers to out.log
    or_die "dup2"
    sys_close rbx               ; the copy in fd 1 keeps the file open

    print_lit "this line goes to out.log", 10
    eprint_lit "this line still goes to the terminal", 10
    sys_exit 0
```
```text
this line still goes to the terminal
```
and `out.log` contains:
```text
this line goes to out.log
```

## Notes
- **Close the original afterwards** (`sys_close rbx` above). Otherwise the file has two descriptors, which matters for pipes and sockets.
- If `NEWFD` was open, it is closed silently first, and any error from that close is lost.
- If `OLDFD` equals `NEWFD`, nothing happens and `rax` = `NEWFD`.
- **Redirecting a child process:** after [[sys_fork]], the child calls `sys_dup2 pipe_write_end, STDOUT`, closes the pipe descriptors, then [[sys_execve]]. The new program writes into the pipe without knowing it. See [[Recipe - Run Another Program]].

## Under the hood
```nasm
    ; sys_dup2 rbx, STDOUT  expands to:
    sys SYS_dup2, rbx, 1
```

## See also
- [[sys_dup]]: copy to the lowest free number
- [[sys_pipe]], [[sys_fork]], [[sys_execve]]
- [[sys_close]]
- [[Recipe - Run Another Program]]
