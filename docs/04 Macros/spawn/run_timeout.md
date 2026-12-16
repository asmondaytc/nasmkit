---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# run_timeout

Run a program, but for at most `MS` milliseconds: if it is still running then, it is killed with `SIGKILL`, collected, and `rax` = `-ETIMEDOUT`.

## Syntax
```nasm
run_timeout ARGV, MS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ARGV` | address of an array of string pointers ending with a 0 pointer; `ARGV[0]` is the program (searched in `PATH` if it has no `/`) | label (e.g. from [[def_argv]]), register, `qword [mem]` |
| `MS` | the time limit in milliseconds | immediate, register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable).
- `rax` = `-ETIMEDOUT` (-110) if the limit was reached; the program has been killed and reaped, nothing is left behind.
- `rdx` = its pid.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; run_timeout.asm - give a program at most half a second
%include "spawn.inc"
%include "fmt.inc"

def_argv slow,  "sleep", "10"
def_argv quick, "sh", "-c", "echo quick; exit 4"

section .text
global _start
_start:
    run_timeout slow, 500
    cmp rax, -ETIMEDOUT
    jne .finished
    print_lit "sleep 10: timed out, killed", 10
    run_timeout quick, 500
.finished:
    print "status %d\n", rax
    sys_exit 0
```
```text
sleep 10: timed out, killed
quick
status 4
```

## Notes
- The wait is precise: the routine sleeps in `poll` on a pidfd of the child and wakes the moment it ends or the time is up. No busy loop, no `SIGALRM`.
- **Only the program itself is killed.** If it started children of its own (a shell script, `sh -c "a; b"`), those keep running. To give a script a time limit, have it `exec` the long-running command, or use the `timeout(1)` program: `def_argv t, "timeout", "5", "make"`.
- `SIGKILL` cannot be caught, so the program gets no chance to clean up. For a polite stop, use [[spawn]], [[wait_pid]] with a limit, then [[kill_pid]] `SIGTERM`, then wait again.

## Under the hood
```nasm
    push ARGV
    push MS
    pop rsi
    pop rdi
    call nk_run_timeout  ; spawn; wait_pid(pid, ms); on -ETIMEDOUT kill(pid, SIGKILL) + wait_pid(pid, -1)
```

## See also
- [[wait_pid]], [[kill_pid]], [[run]]
- [[spawn.inc]]
