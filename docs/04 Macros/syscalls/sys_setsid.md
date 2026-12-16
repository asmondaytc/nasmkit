---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_setsid

Start a new session with the calling process as its leader, detached from the controlling terminal. The first step of turning a program into a daemon.

**Syscall:** number 112 (`SYS_setsid`) · `man 2 setsid` · `pid_t setsid(void);`

## Syntax
```nasm
sys_setsid
```

## Parameters
None.

## Result
- `rax` = the new session ID, which equals the caller's PID. The caller also becomes leader of a new process group.
- `rax` = `-EPERM` (1) if the caller already leads a process group (for example a program started directly from an interactive shell). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11
- **Preserves:** everything else

## Example
Fork, and let the child start its own session:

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
    sys_wait status
    print_lit "parent: child exited with "
    movzx eax, byte [status + 1]
    print_udec rax
    print_nl
    sys_exit 0
.child:
    sys_setsid                      ; rax = new session id = our pid
    or_die "setsid"
    mov rbx, rax
    sys_getpid
    cmp rax, rbx
    jne .wrong
    print_lit "child: leads a new session (id = its pid)", 10
    sys_setsid                      ; already a session leader
    mov r15, rax
    print_lit "child: setsid again: "
    print_sdec r15
    print_lit "  (-EPERM)", 10
    sys_exit 3
.wrong:
    sys_exit 1
```
```text
child: leads a new session (id = its pid)
child: setsid again: -1  (-EPERM)
parent: child exited with 3
```

## Notes
- **Fork first.** A shell makes each command a process-group leader, so calling `setsid` in the program itself usually fails with `-EPERM`. A forked child is never a group leader.
- After `setsid` the process has no controlling terminal: Ctrl-C in the old terminal no longer reaches it, and the terminal closing does not send it `SIGHUP`.
- A classic daemon: fork, `setsid` in the child, [[sys_chdir]] to `/`, [[sys_umask]] 0, and redirect stdin, stdout, stderr to `/dev/null` with [[sys_dup2]].

## Under the hood
```nasm
    ; sys_setsid  expands to:
    mov eax, 112
    syscall
```

## See also
- [[sys_fork]], [[sys_getpid]], [[sys_getppid]]
- [[sys_dup2]], [[sys_chdir]], [[sys_umask]]
- [[Process and Signal Constants]]
