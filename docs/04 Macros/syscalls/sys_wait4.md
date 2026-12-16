---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_wait4

Wait for a child process to change state (usually: to exit), collect its exit status, and remove it from the process table.

**Syscall:** number 61 (`SYS_wait4`) · `man 2 wait4` · `pid_t wait4(pid_t pid, int *wstatus, int options, struct rusage *rusage);`

## Syntax
```nasm
sys_wait4 PID, STATUS, OPTIONS, RUSAGE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PID` | which child: a PID; -1 = any child; 0 = any child in our process group | register, immediate |
| `STATUS` | address of a 32-bit `int` to receive the status, or 0 if you do not need it | label, register, 0 |
| `OPTIONS` | 0 = block until a child changes state; `WNOHANG` (1) = return at once | immediate |
| `RUSAGE` | address of a `struct rusage` (144 bytes) for resource usage, or 0 | label, register, 0 |

## Result
- `rax` = the PID of the child that was collected.
- `rax` = 0: only with `WNOHANG`, when matching children exist but none has finished yet.
- `rax` = `-errno`: `-ECHILD` (10, no such child, or no children left), `-EINTR` (4, interrupted by a signal), `-EINVAL` (22, bad options). See [[Error Handling]].

### Decoding the status
| Condition | Test | Value |
|---|---|---|
| exited normally | `status & 0x7f == 0` | exit code = `(status >> 8) & 0xff`, the byte at `STATUS + 1` |
| killed by a signal | `status & 0x7f` is non-zero (and not 0x7f) | signal number = `status & 0x7f`; bit 0x80 = core dumped |
| stopped | `status & 0xff == 0x7f` | only reported with `WUNTRACED` (2) |

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
Poll a child with `WNOHANG`, then wait for it and decode its exit code:

```nasm
%include "io.inc"

section .bss
status: resd 1

section .text
global _start
_start:
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    mov r12, rax                ; child pid

    sys_wait4 r12, status, WNOHANG, 0   ; poll: child still running?
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "WNOHANG returned "
    print_sdec r15
    print_nl

    sys_wait4 r12, status, 0, 0         ; now block until it exits
    or_die "wait4"
    cmp rax, r12
    jne .odd
    mov eax, [status]
    test eax, 0x7f              ; low 7 bits 0 = exited normally
    jnz .signalled
    print_lit "child exited, code "
    movzx eax, byte [status + 1]
    print_udec rax
    print_nl
    sys_exit 0
.signalled:
.odd:
    fail "unexpected wait result"

.child:
    mov qword [ts], 0
    mov qword [ts + 8], 100000000  ; 0.1 s
    sys_nanosleep ts, 0
    sys_exit 42

section .bss
ts: resq 2
```
```text
WNOHANG returned 0
child exited, code 42
```

## Notes
- **The status is a 32-bit int.** Reserve it with `resd 1` and read the exit code with `movzx eax, byte [status + 1]`.
- **Zombies:** a child that exits stays in the process table until its parent waits for it. Servers that fork per client should reap regularly; [[Example - echo_server]] loops `sys_wait4 -1, 0, WNOHANG, 0` until it returns 0 or an error.
- `-ECHILD` is the normal "nothing left to wait for" signal in a reap loop, not a real failure.
- `wait4` is the general form. [[sys_wait]] is the common case `sys_wait4 -1, STATUS, 0, 0`.
- The fourth argument goes in r10; the macro takes care of it.

## Under the hood
```nasm
    ; sys_wait4 r12, status, WNOHANG, 0  expands to:
    sys SYS_wait4, r12, status, 1, 0
```

## See also
- [[sys_wait]]: wait for any child
- [[sys_fork]], [[sys_execve]], [[sys_kill]]
- [[sys_exit]]: where the exit code comes from
- [[Process and Signal Constants]]
- [[Example - echo_server]]
