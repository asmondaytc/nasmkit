---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# wait_pid

Wait for a child started with [[spawn]] or [[spawn_io]] to end, for ever or for at most `MS` milliseconds: `rax` = its status, or `-ETIMEDOUT` if it is still running.

## Syntax
```nasm
wait_pid PID [, MS]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PID` | the child's pid, from [[spawn]] | register, `qword [mem]` |
| `MS` | optional: the most milliseconds to wait; -1 (default) = for ever; 0 = only check | immediate, register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable). `rdx` = `PID`.
- `rax` = `-ETIMEDOUT` if it has not ended within `MS`: it keeps running and you can wait again (or [[kill_pid]] it).
- `rax` = `-ECHILD` if `PID` is not a child of yours or was already collected.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; wait_pid.asm - wait with a time limit, then stop it
%include "spawn.inc"
%include "fmt.inc"

def_argv nap, "sleep", "30"

section .text
global _start
_start:
    spawn nap
    or_die "spawn"
    mov rbx, rax
    wait_pid rbx, 0                 ; just look: still running?
    print "after 0 ms:   %d\n", rax
    wait_pid rbx, 200
    print "after 200 ms: %d (-ETIMEDOUT = %d)\n", rax, -ETIMEDOUT
    kill_pid rbx, SIGTERM
    wait_pid rbx                    ; no limit
    print "after SIGTERM: %d\n", rax
    wait_pid rbx
    print "once more:     %d (-ECHILD: already collected)\n", rax
    sys_exit 0
```
```text
after 0 ms:   -110
after 200 ms: -110 (-ETIMEDOUT = -110)
after SIGTERM: 143
once more:     -10 (-ECHILD: already collected)
```

## Notes
- After a successful `wait_pid` the child is gone (reaped); its pid may be reused by a new process later. Do not wait for it or send it signals again.
- **How the limit works:** with `MS` ≥ 0 a pidfd (`pidfd_open`, Linux 5.3+) is watched with `poll`, which wakes up at once when the child ends. On an older kernel it falls back to checking every 1, 2, 4 … 32 ms.
- Signals that arrive during the wait do not end it early (`EINTR` is retried, with the time left).

## Under the hood
```nasm
    push PID
    push MS
    pop rsi
    pop rdi
    call nk_wait_pid
```
[[nk_wait_pid]]: `MS` < 0 → `wait4(pid, &status, 0)`. Otherwise `wait4(pid, WNOHANG)` first (a child that has already ended, or a pid that is not a child, is answered at once), then `pidfd_open(pid)`, `poll` it until the deadline (on the monotonic clock), close it, and `wait4`. The status word is decoded: low 7 bits 0 → exit status in bits 8–15; else 128 + the signal.

## See also
- [[wait_any]], [[kill_pid]], [[spawn]], [[run_timeout]]
- [[spawn.inc]]
