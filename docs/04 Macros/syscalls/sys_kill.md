---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_kill

Send a signal to a process or a group of processes. Despite the name it can send any signal, and signal 0 sends nothing and only checks that the process exists.

**Syscall:** number 62 (`SYS_kill`) · `man 2 kill` · `int kill(pid_t pid, int sig);` · signal list: `man 7 signal`

## Syntax
```nasm
sys_kill PID, SIGNAL
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PID` | > 0: that process. 0: every process in our process group. -1: every process we may signal. < -1: the process group `-PID` | register, immediate |
| `SIGNAL` | signal number: `SIGTERM` (15), `SIGKILL` (9), `SIGINT` (2), `SIGCHLD` (17), …; 0 = existence check only | immediate, register |

## Result
- `rax` = 0 on success (the signal was sent, not necessarily handled yet).
- `rax` = `-errno`: `-ESRCH` (3, no such process), `-EPERM` (1, not allowed to signal it), `-EINVAL` (22, bad signal number). See [[Error Handling]]. `ESRCH` is not defined in `syscalls.inc`.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Fork a child that waits for a signal, check it exists, terminate it, and read the signal number from its wait status:

```nasm
%include "io.inc"

%define SYS_pause 34

section .bss
status: resd 1

section .text
global _start
_start:
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    mov r12, rax

    sys_kill r12, 0             ; signal 0: only checks the pid exists
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "kill(pid, 0): "
    print_sdec r15
    print_nl

    sys_kill r12, SIGTERM
    or_die "kill"
    sys_wait4 r12, status, 0, 0
    print_lit "child killed by signal "
    mov eax, dword [status]         ; the status is a 4-byte int
    and eax, 0x7f               ; low 7 bits = terminating signal
    print_udec rax
    print_nl
    sys_exit 0

.child:
    sys SYS_pause               ; sleep until a signal arrives
    sys_exit 0
```
```text
kill(pid, 0): 0
child killed by signal 15
```

## Notes
- **`SIGTERM` asks, `SIGKILL` forces.** A program can catch or ignore `SIGTERM` (and `SIGINT`, Ctrl+C), but never `SIGKILL` or `SIGSTOP`.
- **Signal 0** tests whether a PID exists and you may signal it: 0 = yes, `-ESRCH` = gone, `-EPERM` = exists but belongs to someone else.
- **`PID` -1 signals every process you own** (except init and yourself). Passing -1 by mistake, for example a failed fork result, can kill your whole session. Check PIDs before using them.
- A killed child still needs reaping with [[sys_wait4]]; its status gives the signal number in the low 7 bits.
- The constants defined in `syscalls.inc` are `SIGHUP`, `SIGINT`, `SIGQUIT`, `SIGKILL`, `SIGTERM` and `SIGCHLD`. See [[Process and Signal Constants]].

## Under the hood
```nasm
    ; sys_kill r12, SIGTERM  expands to:
    sys SYS_kill, r12, 15
```

## See also
- [[sys_fork]], [[sys_wait4]], [[sys_getpid]]
- [[Process and Signal Constants]]
