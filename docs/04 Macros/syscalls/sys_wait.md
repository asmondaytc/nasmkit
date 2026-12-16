---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_wait

Wait until any child process exits and collect its status. The short form of [[sys_wait4]].

**Syscall:** number 61 (`SYS_wait4`) · `man 2 wait` · `pid_t wait(int *wstatus);` = `wait4(-1, wstatus, 0, NULL)`

## Syntax
```nasm
sys_wait STATUS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STATUS` | address of a 32-bit `int` for the status, or 0 | label, register, 0 |

## Result
- `rax` = PID of the child that exited. The status is decoded as in [[sys_wait4#Decoding the status]]: exit code at byte `STATUS + 1` when `status & 0x7f` is 0.
- `rax` = `-ECHILD` (10): there are no children left to wait for.
- `rax` = `-EINTR` (4): a signal arrived. See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
Start three children and reap them all, stopping at `-ECHILD`:

```nasm
%include "io.inc"

section .bss
status: resd 1

section .text
global _start
_start:
    mov r12d, 1                 ; start children 1, 2, 3
.spawn:
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    inc r12d
    cmp r12d, 3
    jbe .spawn

    xor r13d, r13d              ; r13 = number reaped
    xor r14d, r14d              ; r14 = sum of exit codes
.reap:
    sys_wait status
    cmp rax, -ECHILD            ; no children left
    je .done
    or_die "wait"
    inc r13
    movzx eax, byte [status + 1]
    add r14, rax
    jmp .reap
.done:
    print_lit "reaped "
    print_udec r13
    print_lit " children, exit codes sum to "
    print_udec r14
    print_nl
    sys_exit 0

.child:
    sys_exit r12                ; each child exits with its number
```
```text
reaped 3 children, exit codes sum to 6
```

## Notes
- **It blocks** until a child exits. If you have no children it returns `-ECHILD` at once, so a "reap everything" loop always ends.
- Children finish in any order; use the PID in `rax` to tell which one it was.
- To wait for one particular child, or to poll without blocking, use [[sys_wait4]] with a PID or `WNOHANG`.
- `-ECHILD` (10) is defined in `syscalls.inc`, so `cmp rax, -ECHILD` works as shown.

## Under the hood
```nasm
    ; sys_wait status  expands to:
    sys SYS_wait4, -1, status, 0, 0
```

## See also
- [[sys_wait4]]: full control
- [[sys_fork]], [[sys_exit]]
- [[Recipe - Run Another Program]]
