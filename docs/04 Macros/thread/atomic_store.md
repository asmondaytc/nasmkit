---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# atomic_store

Write a qword to memory with a full memory barrier: every other thread sees the new value, and everything this thread wrote before it, before anything this thread does after it. For flags that tell other threads "ready" or "stop".

## Syntax
```nasm
atomic_store ADDR, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDR` | address of the qword (8-byte aligned) | label, register, `qword [mem]` holding the address |
| `N` | the value to write | immediate, register, `qword [mem]` |

## Result
- `[ADDR]` = `N`. No value is returned in a register.
- The store and all earlier stores of this thread are visible to the other threads before any later load or store of this thread is done.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A stop flag. Four threads count as fast as they can until they see `stop` become 1; the main thread sets it after 100 ms and joins them:

```nasm
; atomic_store.asm - a stop flag: main tells four busy threads to finish
%include "fmt.inc"
%include "thread.inc"
%include "time.inc"

section .bss
stop:    resq 1                         ; 0 = keep going, 1 = stop
handles: resq 4

section .text
global _start

; spin(arg): count until told to stop; rax = how far it got
proc spin, arg
    xor eax, eax
    .while qword [stop] == 0            ; a plain read: sees the store soon
        inc rax
        pause                           ; (be kind to the other hyperthread)
    .endw
endproc

_start:
    xor ebx, ebx
    .while rbx < 4
        thread_start spin, 0
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    sleep_ms 100
    atomic_store stop, 1                ; every thread sees it after this point
    xor ebx, ebx
    xor r12d, r12d                      ; threads that got anywhere
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        .if rax > 1000
            inc r12
        .endif
        inc rbx
    .endw
    print "all 4 threads stopped; %d of them counted past 1000\n", r12
    sys_exit 0
```
```text
all 4 threads stopped; 4 of them counted past 1000
```
How far each thread counted varies (about 7 million each here); that all four stop, and that the program ends after 0.1 s, does not.

## Notes
- **Reading a flag needs nothing special:** a plain `mov` (or `.while qword [stop] == 0`) reads an aligned qword in one piece, and in assembly every such read really goes to memory (there is no compiler that could keep it in a register, as in C without `volatile`).
- **Is the barrier needed?** On x86-64 a plain `mov qword [stop], 1` would also stop the threads above: stores become visible to other cores in program order, and soon. What a plain store does *not* promise is the order between it and a **later load** of the same thread: the CPU may do the load first while the store still waits in its store buffer. `atomic_store` (an `xchg`, which always locks) waits until the store is visible. That matters in handshakes where a thread writes its own flag and then reads another thread's (Dekker's and Peterson's locks). For "publish the data, then set the ready flag", a plain store would do; `atomic_store` is the safe default and costs about 20 cycles.
- **Publish data with it:** write the results, then `atomic_store ready, 1`. A thread that sees `ready` = 1 (with a plain read) also sees the results, because x86-64 keeps a thread's stores in order and its loads in order.
- **The waiting side:** a loop that only waits for the flag should contain `pause` (as above), which tells the CPU it is a spin loop: less power, and the other hyper-thread of the core runs faster. For waits longer than microseconds, sleep instead: [[thread_join]], a [[mutex_lock]], or [[sleep_ms]] in the loop.
- To read the old value at the same time, use `xchg` yourself (`mov rax, 1` / `xchg [flag], rax`), or [[atomic_cas]] to change it only from a known value.

## Under the hood
```nasm
    ; rdi = ADDR, rsi = N
    xchg [rdi], rsi                     ; xchg with memory is always locked: a full barrier
```
See [[XCHG]], [[MFENCE]] and [[thread.inc#Memory order on x86-64]].

## See also
- [[atomic_cas]], [[atomic_add]], [[thread_join]]
- [[thread.inc]], [[PAUSE]]
