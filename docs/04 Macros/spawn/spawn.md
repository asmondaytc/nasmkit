---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# spawn

Start a program in the background and return at once: `rax` = its pid. Your program goes on; collect the child later with [[wait_pid]] or [[wait_any]].

## Syntax
```nasm
spawn ARGV
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ARGV` | address of an array of string pointers ending with a 0 pointer; `ARGV[0]` is the program (searched in `PATH` if it has no `/`) | label (e.g. from [[def_argv]]), register, `qword [mem]` |

## Result
- `rax` = the child's pid (> 0), or `-errno` if it could not be started (`-ENOENT`, `-EACCES`, ...). A failed start leaves no child behind.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; spawn.asm - three programs at the same time
%include "spawn.inc"
%include "fmt.inc"
%include "time.inc"

def_argv job1, "sh", "-c", "sleep 0.3; echo job 1 done"
def_argv job2, "sh", "-c", "sleep 0.1; echo job 2 done"
def_argv job3, "sh", "-c", "sleep 0.2; echo job 3 done"

section .text
global _start
_start:
    time_mono
    mov r15, rax                    ; start time, ns
    spawn job1
    or_die "spawn"
    mov rbx, rax                    ; keep the pids
    spawn job2
    or_die "spawn"
    mov r12, rax
    spawn job3
    or_die "spawn"
    mov r13, rax
    print_lit "all three started", 10
    wait_pid rbx                    ; reap every one
    wait_pid r12
    wait_pid r13
    time_mono
    sub rax, r15
    xor edx, edx
    mov ecx, 100000000              ; in tenths of a second
    div rcx
    print "finished after %d tenths of a second, not 6\n", rax
    sys_exit 0
```
```text
all three started
job 2 done
job 3 done
job 1 done
finished after 3 tenths of a second, not 6
```

## Notes
- **Collect every child.** A child that has ended stays in the process table as a *zombie* until you wait for it. One or two do not matter in a short program; a long-running program that spawns in a loop must call [[wait_pid]] / [[wait_any]] for each.
- Starting is synchronous: when `spawn` returns, the new program has been loaded (`execve` succeeded) or the error is in `rax`. That is why "not found" is reported here, not later.
- The child shares your stdin, stdout and stderr (the jobs above print to the same terminal). For other descriptors, [[spawn_io]].
- If your program sets `SIGCHLD` to `SIG_IGN`, the kernel reaps children by itself and [[wait_pid]] returns `-ECHILD`. Leave `SIGCHLD` alone when using these macros.

## Under the hood
```nasm
    push ARGV
    push -1
    push -1
    push -1
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    call nk_spawn_io
```

## See also
- [[wait_pid]], [[wait_any]], [[kill_pid]], [[spawn_io]]
- [[Example - par]]: a job runner built on these
- [[spawn.inc]]
