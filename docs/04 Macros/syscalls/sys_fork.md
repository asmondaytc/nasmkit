---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_fork

Create a new process that is a copy of the current one. Both processes continue from the instruction after the call; only the value in `rax` tells them apart.

**Syscall:** number 57 (`SYS_fork`) · `man 2 fork` · `pid_t fork(void);`

## Syntax
```nasm
sys_fork
```

## Parameters
None.

## Result
**It returns twice**, once in each process:
- In the **parent**: `rax` = the child's process ID (positive).
- In the **child**: `rax` = 0.
- On failure (only in the parent, no child exists): `rax` = `-EAGAIN` (11, process limit reached) or `-ENOMEM` (12). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11
- **Preserves:** everything else, in both processes: the child starts with the parent's register values

## Example
The child prints and exits with 7; the parent waits for it and reports the status:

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
    jz .child                   ; 0 in the child

    mov rbx, rax                ; parent: rax = child's pid
    sys_wait status             ; wait for it to finish
    print_lit "parent: child exited with status "
    movzx eax, byte [status + 1] ; exit code = bits 8..15
    print_udec rax
    print_nl
    sys_exit 0

.child:
    print_lit "child: hello", 10
    sys_exit 7
```
```text
child: hello
parent: child exited with status 7
```

## Notes
- **Check for errors before testing for 0.** `or_die` first, then `test rax, rax` / `jz .child`. A negative error value is not zero, so without the check a failed fork looks like "I am the parent".
- **The child must end with [[sys_exit]].** Otherwise it falls through into the parent's code and both run it.
- **Everything is copied:** memory (copy-on-write, so it is cheap), registers, and all open descriptors. Both processes share the open files behind those descriptors, including file positions. Close the copies each side does not need, especially pipe ends (see [[sys_pipe]]).
- **Reap your children** with [[sys_wait]] or [[sys_wait4]]. A finished child that nobody waits for stays as a "zombie" until the parent exits. [[Example - echo_server]] reaps with `WNOHANG` in its accept loop.
- **Output order is not guaranteed** between the two processes. In the example the parent waits before printing, so the child's line always comes first.
- To run a different program, the child calls [[sys_execve]].

## Under the hood
```nasm
    ; sys_fork  expands to:
    mov eax, 57
    syscall
```

## See also
- [[sys_execve]]: replace the child with another program
- [[sys_wait]], [[sys_wait4]]: wait for the child
- [[sys_pipe]], [[sys_dup2]]: connect parent and child
- [[sys_kill]]
- [[Recipe - Run Another Program]]
- [[Example - echo_server]]
