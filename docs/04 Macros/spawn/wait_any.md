---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# wait_any

Wait for whichever child ends first: `rax` = its status, `rdx` = its pid. `-ECHILD` when there are no children left; `-ETIMEDOUT` if none ended within `MS` milliseconds.

## Syntax
```nasm
wait_any [MS]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `MS` | optional: the most milliseconds to wait; -1 (default) = for ever; 0 = only check | immediate, register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable), `rdx` = the pid of the child that ended.
- `rax` = `-ECHILD` when you have no children (all collected); `-ETIMEDOUT` when `MS` passed and they are all still running.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; wait_any.asm - collect children in the order they finish
%include "spawn.inc"
%include "fmt.inc"

def_argv slow,   "sh", "-c", "sleep 0.3; exit 3"
def_argv medium, "sh", "-c", "sleep 0.2; exit 2"
def_argv fast,   "sh", "-c", "sleep 0.1; exit 1"

section .text
global _start
_start:
    spawn slow
    spawn medium
    spawn fast
    wait_any 50
    print "after 50 ms: %d\n", rax
.next:
    wait_any
    cmp rax, -ECHILD
    je .all_done
    print "a child ended with %d\n", rax
    jmp .next
.all_done:
    print_lit "no children left", 10
    sys_exit 0
```
```text
after 50 ms: -110
a child ended with 1
a child ended with 2
a child ended with 3
no children left
```

## Notes
- The natural loop for running several jobs: start a few, `wait_any`, start the next one in the freed slot ([[Example - par]] does this, and uses the timeout to stop jobs that run too long).
- Any child counts, including ones started some other way (`sys_fork`). Children that [[run]], [[run_capture]] and the other "run" macros start are always collected by them, so they never show up here.
- With a time limit, `wait_any` checks with `wait4(-1, WNOHANG)` and sleeps 1, 2, 4 … 32 ms in between (there is no pidfd for "any child"), so it reacts within 32 ms. Without one (`MS` = -1) it sleeps in `wait4` and reacts at once.

## Under the hood
```nasm
    push MS
    pop rdi
    call nk_wait_any     ; = nk_wait_pid(-1, MS)
```

## See also
- [[wait_pid]], [[spawn]]
- [[spawn.inc]]
