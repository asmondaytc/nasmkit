---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_exit

End the program immediately with an exit status. Every program started at `_start` must end with it: there is nowhere to return to.

**Syscall:** number 231 (`SYS_exit_group`) · `man 2 exit_group` · `void exit_group(int status);`

## Syntax
```nasm
sys_exit STATUS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STATUS` | exit status: 0 = success, 1–255 = failure. Only the low 8 bits are kept | register, immediate, `qword [mem]` |

## Result
Does not return. The parent (usually the shell) receives `STATUS & 0xFF`: in a shell, `echo $?`.

## Registers
Irrelevant: the program ends. (It loads rdi and rax.)

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    print_lit "exiting with status 3", 10
    sys_exit 3
```
```sh
./build/sys_exit; echo "status $?"
```
```text
exiting with status 3
status 3
```

## Notes
- **It uses `exit_group`, not `exit`.** `exit_group` ends every thread of the process. The plain `exit` syscall (60, `SYS_exit`) ends only the calling thread; in a single-threaded program both behave the same. Use [[sys_exit_thread]] if you really want to end one thread.
- **Only 8 bits survive:** `sys_exit 256` reports status 0. Keep statuses in 0–255.
- **Nothing is flushed or cleaned up.** The kernel closes descriptors and frees memory, but buffered output in your own buffers is lost. The nasmkit print macros write directly, so they are unaffected.
- **In a program with `global main`** (linked with libc) prefer returning from `main` with `ret` or calling C's `exit`, which flushes stdio buffers (`printf` output). `sys_exit` skips that. See [[Program Entry - _start vs main]].
- Without `sys_exit`, execution runs past the end of your code into whatever bytes follow, and usually crashes with a segmentation fault.
- [[fail]] and [[or_die]] print a message and exit with status 1.

## Under the hood
```nasm
    ; sys_exit 3  expands to:
    push 3
    pop rdi
    mov eax, 231          ; SYS_exit_group
    syscall
```

## See also
- [[fail]], [[or_die]], [[die]]: exit with an error message
- [[sys_exit_thread]]: end only the calling thread (`SYS_exit`, 60)
- [[sys_wait4]]: how a parent reads the status
- [[Program Entry - _start vs main]]
- [[Your First Program]]
