---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# kill_pid

Send a signal to a process: `SIGTERM` to ask it to stop, `SIGKILL` to stop it for sure, 0 to check that it exists. `rax` = 0 or `-errno`.

## Syntax
```nasm
kill_pid PID, SIG
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PID` | the process (from [[spawn]]) | register, `qword [mem]` |
| `SIG` | signal number: `SIGTERM`, `SIGKILL`, `SIGINT`, `SIGHUP`, `SIGUSR1`, ... or 0 | immediate, register, `qword [mem]` |

## Result
- `rax` = 0 if the signal was sent; `-ESRCH` no such process; `-EPERM` not allowed (another user's process); `-EINVAL` bad signal number.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; kill_pid.asm - stop a background program
%include "spawn.inc"
%include "fmt.inc"

def_argv nap, "sleep", "30"

section .text
global _start
_start:
    spawn nap
    or_die "spawn"
    mov rbx, rax
    kill_pid rbx, 0                 ; signal 0: only "does it exist?"
    print "kill 0:        %d\n", rax
    kill_pid rbx, SIGTERM
    print "kill SIGTERM:  %d\n", rax
    wait_pid rbx
    print "it ended with: %d (128 + %d)\n", rax, SIGTERM
    sys_exit 0
```
```text
kill 0:        0
kill SIGTERM:  0
it ended with: 143 (128 + 15)
```

## Notes
- Sending a signal does not wait. The program may take a moment to stop, or ignore `SIGTERM` altogether. Follow it with [[wait_pid]] (with a limit, then `SIGKILL` if needed).
- A child that has ended but has not been collected yet is a zombie: `kill_pid` on it still returns 0. After [[wait_pid]], the pid is free and may later belong to an unrelated process, so do not signal it again.
- `PID` is used as given: a negative value signals a whole process group, -1 every process you may signal. Pass only pids you got from [[spawn]].
- `SIGUSR1`, `SIGPIPE`, `SIGALRM`, `SIGSEGV`, `SIGABRT` and `SIGSTOP` are defined by [[spawn.inc]] if [[syscalls.inc]] does not have them; see also [[Process and Signal Constants]].

## Under the hood
```nasm
    push PID
    push SIG
    pop rsi
    pop rdi
    call nk_kill_pid     ; the kill system call
```

## See also
- [[wait_pid]], [[run_timeout]], [[sys_kill]]
- [[spawn.inc]]
