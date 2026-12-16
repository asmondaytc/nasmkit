---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# thread_start

Start a function in a new thread: `FUNC(ARG)` runs at the same time as the code after the macro. `rax` = a handle for [[thread_join]], or `-errno`.

## Syntax
```nasm
thread_start FUNC, ARG
thread_start FUNC, ARG, STACK
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FUNC` | the function the thread runs, called as `FUNC(ARG)` with the C calling convention (a [[proc]] works) | label, register, `qword [mem]` |
| `ARG` | any 64-bit value, passed to `FUNC` in `rdi`: a number, or the address of the thread's data | immediate, register, label, `qword [mem]` |
| `STACK` | the thread's stack size in bytes; 0 or left out = 1 MiB | immediate, register, `qword [mem]` |

## Result
- `rax` = the thread's handle (an address; keep it, you need it for [[thread_join]]), or a negative `-errno` if the thread could not be made: `-ENOMEM` (no memory for its stack), `-EAGAIN` (too many threads or processes for this user).
- The new thread starts at once and runs `FUNC(ARG)`. When `FUNC` returns, the thread ends; its `rax` is kept for [[thread_join]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp
- `FUNC` starts with an empty stack (16-byte aligned as the C convention wants) and must keep rbx, rbp and r12–r15 (a `proc` with `uses` does). It must return with `ret`: there is nothing to return to but the code that ends the thread.

## Example
```nasm
; thread_start.asm - four threads, each adds up a range of numbers
%include "fmt.inc"
%include "thread.inc"

section .bss
handles: resq 4

section .text
global _start

; sum_to(n) = 1 + 2 + ... + n, the slow way
proc sum_to, n
    xor eax, eax
    mov rcx, [n]
    .while rcx != 0
        add rax, rcx
        dec rcx
    .endw
endproc

_start:
    xor ebx, ebx
    .while rbx < 4
        lea rax, [rbx + 1]
        imul rax, rax, 1000000          ; thread i adds up 1 .. (i+1) million
        thread_start sum_to, rax
        .if rax < 0
            fail "thread_start failed"
        .endif
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        lea rcx, [rbx + 1]
        print "thread %d: 1 + ... + %d000000 = %d\n", rbx, rcx, rax
        inc rbx
    .endw
    sys_exit 0
```
```text
thread 0: 1 + ... + 1000000 = 500000500000
thread 1: 1 + ... + 2000000 = 2000001000000
thread 2: 1 + ... + 3000000 = 4500001500000
thread 3: 1 + ... + 4000000 = 8000002000000
```
The four sums run at the same time; the results are printed after [[thread_join]], in a fixed order, whichever thread finished first.

## Notes
- **Join every thread** you start: [[thread_join]] gives back the result and frees the thread's memory (its stack). A thread that is never joined keeps its memory until the program ends.
- **The thread shares everything** with the rest of the program: memory, open files, the current directory, signal handlers. What it writes to a global variable, the others see. See [[thread.inc#What threads share]].
- **`ARG` is one value.** To give a thread more, put the values in memory (a struct in `.bss`, or a block from [[mem_alloc]]) and pass its address. Do not pass the address of a [[local]] variable of a function that returns before the thread has finished with it.
- **Ending a thread:** return from `FUNC`. Do not use [[sys_exit]] in a thread: it ends the whole program, all threads with it. ([[sys_exit_thread]] ends only the calling thread, but then `thread_join` gets no result.)
- **Stack size:** 1 MiB is plenty for nasmkit code ([[xxh64_file]] and [[sha256_file]], which read through a 64 KiB buffer on the stack, are the biggest users). Thousands of threads with small stacks: `thread_start FUNC, ARG, 65536`. Running off the end of the stack crashes at once (a guard page) and [[crash_report]] still reports it: each thread has its own 64 KiB signal stack for the report.
- **No C library** in a thread: there is no libc thread setup (no thread-local storage), so a thread must run nasmkit code and system calls only, even in a `main` program.
- Starting a thread costs about two system calls (`mmap` for its memory, `clone`); about 25 microseconds for a start and a join on a Ryzen 5 5600X. For many small pieces of work use [[parallel_for]], which starts one thread per CPU and hands the pieces out.
- After the first `thread_start` the heap ([[mem_alloc]] and friends) takes a lock on every call, for the rest of the program.

## Under the hood
```nasm
    ; rdi = FUNC, rsi = ARG, rdx = STACK
    call nk_thread_start                ; lib/thread.asm
```
[[nk_thread_start]] maps one block: a guard page, the signal stack, a second guard page right below the stack, the stack, and the handle (an `NkThread`: function, argument, result, the mapping, the thread id) at the top. Then `clone` with `CLONE_VM | CLONE_FS | CLONE_FILES | CLONE_SIGHAND | CLONE_THREAD | CLONE_SYSVSEM | CLONE_PARENT_SETTID | CLONE_CHILD_CLEARTID`. The new thread sets up its signal stack (`sigaltstack`), calls `FUNC(ARG)`, stores `rax` in the handle and ends with the `exit` system call (this thread only).

## See also
- [[thread_join]], [[parallel_for]], [[thread_id]], [[cpu_count]]
- [[thread.inc]], [[Recipe - Use All CPU Cores]]
