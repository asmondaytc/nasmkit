---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_waitid

Wait for a child process to change state and get the details in a `siginfo_t`. More precise than [[sys_wait4]]: choose which state changes to wait for, and peek without collecting.

**Syscall:** number 247 (`SYS_waitid`) · `man 2 waitid` · `int waitid(idtype_t idtype, id_t id, siginfo_t *infop, int options);` (the system call has a fifth argument, `struct rusage *`)

## Syntax
```nasm
sys_waitid IDTYPE, ID, INFO, OPTIONS [, RUSAGE]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `IDTYPE` | `P_PID` (1): the child `ID`; `P_PGID` (2): any child in process group `ID`; `P_ALL` (0): any child, `ID` ignored | immediate |
| `ID` | a PID or process-group ID | register, immediate |
| `INFO` | address of a `SIGINFO_SIZE` (128) byte buffer | label, register |
| `OPTIONS` | an OR of `WEXITED` (4), `WSTOPPED` (2), `WNOHANG` (1), `WNOWAIT` (0x01000000); must contain `WEXITED` or `WSTOPPED` | immediate |
| `RUSAGE` | address of a `struct rusage` (144 bytes), or 0 (default) | label, register, 0 |

### siginfo_t fields after waitid
| Name | Offset | Size | Meaning |
|---|---|---|---|
| `si_signo` | 0 | 4 | always `SIGCHLD` (17) |
| `si_code` | 8 | 4 | `CLD_EXITED` (1), `CLD_KILLED` (2), `CLD_DUMPED` (3, killed with core dump) |
| `si_pid` | 16 | 4 | the child's PID |
| `si_status` | 24 | 4 | the exit code for `CLD_EXITED`, else the signal number |

The names are offsets defined in `syscalls.inc`: `mov eax, [info + si_status]`.

## Result
- `rax` = 0 and `INFO` filled when a child changed state.
- `rax` = 0 with `si_pid` = 0 in `INFO`: only with `WNOHANG`, when no child has changed state yet. Clear `si_pid` before the call to tell the cases apart.
- `rax` = `-errno`: `-ECHILD` (10, no such child), `-EINTR` (4), `-EINVAL` (22, bad options or idtype). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10, r8
- **Preserves:** everything else

## Example
Peek at a child's exit with `WNOWAIT`, then collect it:

```nasm
%include "io.inc"

section .bss
info: resb SIGINFO_SIZE             ; siginfo_t, 128 bytes

section .text
global _start
_start:
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    mov rbx, rax                    ; rbx = child pid

    ; peek: report the exit but leave the child waitable
    sys_waitid P_PID, rbx, info, WEXITED | WNOWAIT
    or_die "waitid"
    mov r12d, [info + si_code]
    mov r13d, [info + si_status]
    print_lit "WNOWAIT: si_code "
    print_udec r12
    print_lit " (CLD_EXITED), si_status "
    print_udec r13
    print_nl

    ; collect it for real
    sys_waitid P_PID, rbx, info, WEXITED
    or_die "waitid"
    mov eax, [info + si_pid]
    cmp rax, rbx
    jne .odd
    print_lit "collected the child, exit code "
    mov r13d, [info + si_status]
    print_udec r13
    print_nl

    sys_waitid P_ALL, 0, info, WEXITED  ; no children left
    mov r15, rax
    print_lit "again: "
    print_sdec r15
    print_lit "  (-ECHILD)", 10
    sys_exit 0
.odd:
    fail "unexpected pid"
.child:
    sys_exit 7
```
```text
WNOWAIT: si_code 1 (CLD_EXITED), si_status 7
collected the child, exit code 7
again: -10  (-ECHILD)
```

## Notes
- **The result is 0, not a PID**, unlike [[sys_wait4]]. The PID is in `si_pid`.
- **No status decoding:** the exit code is in `si_status` as a plain number, and `si_code` says whether the child exited or was killed.
- **`WNOWAIT` leaves the child a zombie**, so a later wait still finds it. Useful when one part of a program peeks and another collects.
- All fields are 32-bit: read them with `mov r32, [info + ...]`.

## Under the hood
```nasm
    ; sys_waitid P_PID, rbx, info, WEXITED  expands to:
    sys SYS_waitid, 1, rbx, info, 4, 0
```

## See also
- [[sys_wait4]], [[sys_wait]]
- [[sys_fork]], [[sys_exit]], [[sys_exit_thread]]
- [[Process and Signal Constants]]
- [[Recipe - Run Another Program]]
