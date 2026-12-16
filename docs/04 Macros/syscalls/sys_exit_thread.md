---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_exit_thread

End only the calling thread, with a status. In a single-threaded program this ends the program, like [[sys_exit]].

**Syscall:** number 60 (`SYS_exit`) · `man 2 exit` · `void _exit(int status);` (the system call, not C's `exit`)

## Syntax
```nasm
sys_exit_thread STATUS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STATUS` | exit status, 0-255 (only the low 8 bits are kept) | immediate, register |

## Result
- Does not return.

## Registers
Irrelevant: the thread ends. (It loads rdi and rax.)

## Example
A forked child ends itself with `sys_exit_thread`:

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
    print_lit "child ended with status "
    movzx eax, byte [status + 1]
    print_udec rax
    print_nl
    sys_exit 0
.child:
    sys_exit_thread 5               ; single-threaded: same as sys_exit 5
```
```text
child ended with status 5
```

## Notes
- **[[sys_exit]] uses `exit_group` (231)**, which ends every thread of the process. `sys_exit_thread` uses plain `exit` (60), which ends only the calling thread; the process ends when its last thread does.
- Use it at the end of a thread you started yourself with `clone` (through [[sys]]); calling [[sys_exit]] there would end the whole program. [[thread_start]] does all of this for you.
- In a program with one thread both macros behave the same.
- Like [[sys_exit]], nothing is flushed: libc's stdio buffers are lost.

## Under the hood
```nasm
    ; sys_exit_thread 5  expands to:
    sys SYS_exit, 5
```

## See also
- [[sys_exit]]: end the whole process
- [[sys_wait4]], [[sys_waitid]]: read the status
- [[Syscall Numbers]]
