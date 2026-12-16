---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# thread_join

Wait until a thread started with [[thread_start]] has ended: `rax` = what its function returned. The thread's memory is freed.

## Syntax
```nasm
thread_join HANDLE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `HANDLE` | what [[thread_start]] returned in `rax` | register, `qword [mem]` |

## Result
- `rax` = the value the thread's function returned in `rax`.
- When it returns the thread has ended and its stack and handle are gone: `HANDLE` must not be used again.
- A thread that has already ended is not waited for: `thread_join` returns at once.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; thread_join.asm - threads end in any order; join waits for each in turn
%include "fmt.inc"
%include "thread.inc"
%include "time.inc"

section .bss
handles: resq 3
start:   resq 1

section .text
global _start

; nap(ms): sleep, then return the milliseconds slept
proc nap, ms
    sleep_ms qword [ms]
    mov rax, [ms]
endproc

_start:
    time_mono
    mov [start], rax
    thread_start nap, 300               ; the first one ends last
    mov [handles], rax
    thread_start nap, 200
    mov [handles + 8], rax
    thread_start nap, 100
    mov [handles + 16], rax
    xor ebx, ebx
    .while rbx < 3
        thread_join qword [handles + rbx*8]
        mov r12, rax
        time_mono
        sub rax, [start]
        xor edx, edx
        mov ecx, 100000000              ; to tenths of a second
        div rcx
        print "joined thread %d (slept %d ms) after 0.%d s\n", rbx, r12, rax
        inc rbx
    .endw
    sys_exit 0
```
```text
joined thread 0 (slept 300 ms) after 0.3 s
joined thread 1 (slept 200 ms) after 0.3 s
joined thread 2 (slept 100 ms) after 0.3 s
```
The first join waits 0.3 s for thread 0. By then the other two have ended long ago, so their joins return at once.

## Notes
- **Join each thread once.** A second `thread_join` with the same handle reads memory that was given back to the system: a crash, or worse if the address was used again for a new thread.
- **Join in any order.** Joining in the order you started them is simplest; the total wait is the time of the slowest thread either way.
- **The waiting thread sleeps** in the kernel (no busy loop), so it costs no CPU time while it waits.
- There is no time limit and no way to stop a thread from outside. A thread that should end on request has to look at a flag now and then: see the stop flag in [[atomic_store]].
- **Before the program ends,** join the threads whose work you need: [[sys_exit]] ends every thread at once, wherever it is.
- After `thread_join`, everything the thread wrote to memory is visible to the joining thread: no lock or barrier is needed to read its results.

## Under the hood
```nasm
    ; rdi = HANDLE
    call nk_thread_join                 ; lib/thread.asm
```
[[nk_thread_join]] uses the thread id field of the handle. `clone` was given `CLONE_CHILD_CLEARTID` with that field's address, so when the thread ends the kernel writes 0 there and wakes anyone waiting on it with a futex. `thread_join` loops: while the field is not 0, `futex(&tid, FUTEX_WAIT, tid)` (sleep as long as it still holds that value). Then it reads the result and `munmap`s the thread's block. See [[thread.inc#How thread_join knows a thread has ended]].

## See also
- [[thread_start]], [[parallel_for]], [[atomic_store]]
- [[thread.inc]]
