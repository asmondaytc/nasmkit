---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# thread_id

`rax` = the id of the calling thread: a number the kernel gives each thread, unique while it runs. The program's first thread has the process id.

## Syntax
```nasm
thread_id
```

## Parameters
None.

## Result
- `rax` = the thread id (`gettid`). In the first thread of a program it equals the process id ([[sys_getpid]]); every thread started with [[thread_start]] has its own.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags (in fact only rax, rcx and r11, but count on the full list)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; thread_id.asm - every thread has its own id; the first one's is the process id
%include "fmt.inc"
%include "thread.inc"

section .bss
handles: resq 4
ids:     resq 4

section .text
global _start

proc my_id, slot
    thread_id
    mov rcx, [slot]
    mov [ids + rcx*8], rax              ; each thread writes its own slot
endproc

_start:
    xor ebx, ebx
    .while rbx < 4
        thread_start my_id, rbx
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
    sys_getpid
    mov r12, rax
    thread_id
    mov r13, rax
    print "main thread: id %d, process id %d\n", r13, r12
    xor ebx, ebx
    .while rbx < 4
        mov rax, [ids + rbx*8]
        sub rax, r13
        print "thread %d: id %d (main + %d)\n", rbx, qword [ids + rbx*8], rax
        inc rbx
    .endw
    sys_exit 0
```
```text
main thread: id 3488316, process id 3488316
thread 0: id 3488317 (main + 1)
thread 1: id 3488318 (main + 2)
thread 2: id 3488319 (main + 3)
thread 3: id 3488320 (main + 4)
```
The numbers are different at every run. Here they happen to follow each other; on a busy system other processes take numbers in between.

## Notes
- **For messages and debugging,** for example to see which thread printed a line. To number your own threads 0, 1, 2 ..., pass the number as the `ARG` of [[thread_start]] instead (as above): thread ids are large and not consecutive.
- An id can be reused by a new thread or process once its thread has ended.
- Tools such as `top -H`, `ps -L` and `/proc/PID/task/` show the threads of a program by these ids; gdb shows them as `LWP` numbers.
- It is a system call each time: call it once and keep the value if you need it often.

## Under the hood
```nasm
    call nk_thread_id                   ; lib/thread.asm: mov eax, SYS_gettid / syscall / ret
```

## See also
- [[thread_start]], [[sys_getpid]]
- [[thread.inc]]
