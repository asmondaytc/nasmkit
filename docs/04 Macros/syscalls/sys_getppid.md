---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getppid

Get the process ID of the parent process.

**Syscall:** number 110 (`SYS_getppid`) · `man 2 getppid` · `pid_t getppid(void);`

## Syntax
```nasm
sys_getppid
```

## Parameters
None.

## Result
- `rax` = the parent's process ID. This call cannot fail.

## Registers
- **Clobbers:** rax (result), rcx, r11
- **Preserves:** everything else

## Example
A child compares its parent's PID with the PID the parent had before the fork:

```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_getpid
    mov r12, rax                    ; r12 = my pid
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    sys_wait 0
    sys_exit 0
.child:
    sys_getppid                     ; the child's parent is us
    cmp rax, r12
    jne .wrong
    print_lit "child: my parent is the process that forked me", 10
    sys_exit 0
.wrong:
    fail "unexpected parent"
```
```text
child: my parent is the process that forked me
```

## Notes
- **If the parent has already exited**, the child is adopted by `init` (PID 1) or by a "subreaper" such as the user's session manager, and `getppid` returns that process's PID.
- Run from a shell, the parent is the shell.
- Save `rax` before printing: [[print_lit]] overwrites it.

## Under the hood
```nasm
    ; sys_getppid  expands to:
    mov eax, 110
    syscall
```

## See also
- [[sys_getpid]]
- [[sys_fork]], [[sys_wait4]]
- [[sys_setsid]]
