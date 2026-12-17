---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# mutex_lock

Take a lock (a mutex): wait until no other thread holds it, then hold it until [[mutex_unlock]]. Code between the two runs in one thread at a time.

## Syntax
```nasm
mutex_lock M
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of the mutex: a **dword** that starts as 0 (`mtx: resd 1` in `.bss`, or `dd 0`) | label, register, `qword [mem]` holding the address |

## Result
- The calling thread holds `M`. If another thread held it, the caller slept until it was released.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; mutex_lock.asm - four threads count to a million each, without and with a lock
%include "fmt.inc"
%include "thread.inc"

%define TIMES 1000000

section .bss
handles: resq 4
counter: resq 1
mtx:     resd 1                         ; the mutex: a dword, 0 = free

section .text
global _start

proc unlocked, arg
    xor ecx, ecx
    .while rcx < TIMES
        mov rax, [counter]              ; read ...
        inc rax                         ; ... add one ...
        mov [counter], rax              ; ... write: another thread may have
        inc rcx                         ;     written in between, and is lost
    .endw
endproc

proc locked, arg
    uses rbx
    xor ebx, ebx                        ; rbx: the macros clobber rcx
    .while rbx < TIMES
        mutex_lock mtx
        mov rax, [counter]
        inc rax
        mov [counter], rax
        mutex_unlock mtx
        inc rbx
    .endw
endproc

; run4(func): start four threads running func, wait for them all
proc run4, func
    uses rbx
    mov qword [counter], 0
    xor ebx, ebx
    .while rbx < 4
        thread_start qword [func], 0
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
endproc

_start:
    invoke run4, unlocked
    print "without the mutex: %d\n", qword [counter]
    invoke run4, locked
    print "with the mutex:    %d\n", qword [counter]
    sys_exit 0
```
```text
without the mutex: 1132818
with the mutex:    4000000
```
The first number is different at every run (five other runs gave 1055845, 1200897, 1076453, 1121625 and 1215986) and is always far below 4000000: two threads read the same value, both add one, both write it back, and one of the additions is lost. With the mutex the read-add-write of one thread cannot be interrupted by another's, and the count is right every time.

## Notes
- **One mutex per thing it protects,** and every thread that touches that thing must take it, readers too, unless the reads are single aligned qwords (see [[thread.inc#Memory order on x86-64]]).
- **Hold it briefly.** Do the slow work (computing, reading files, printing) outside, and take the lock only to read or change the shared data.
- **Not recursive:** a thread that calls `mutex_lock` on a mutex it already holds waits for itself for ever (a deadlock). A function that takes the lock must not call another one that takes it too.
- **Two locks:** if a thread ever needs two mutexes at once, every thread must take them in the same order (A then B), or two threads can each hold one and wait for the other for ever.
- **Not a name:** do not call the mutex `lock`: `lock` is an instruction prefix in NASM and the line will not assemble.
- **Cost:** a lock and unlock that nobody else wants is two atomic instructions and no system call: 1 million pairs took 4 ms in one thread here. When threads compete, the waiting ones sleep in the kernel (no CPU time), and each hand-over costs system calls: the four threads above needed about 45 ms. For a single counter, [[atomic_inc]] and [[atomic_add]] are simpler.
- A mutex does not belong to a thread in any checked way: [[mutex_unlock]] from a thread that does not hold it is not detected, it just releases the lock.
- Clear it to 0 only while no thread uses it. It needs no other set-up and no clean-up.

## Under the hood
```nasm
    ; rdi = M
    call nk_mutex_lock                  ; lib/mutex.asm
```
[[nk_mutex_lock]] is the futex mutex of Ulrich Drepper's paper "Futexes Are Tricky". The dword is 0 (free), 1 (held, nobody waiting) or 2 (held, someone may be waiting). First `lock cmpxchg` tries 0 → 1: if that works, done, without the kernel. Otherwise it sets the value to 2 with `xchg` (it gets the lock if the old value was 0) and, while it does not get it, sleeps with `futex(M, FUTEX_WAIT_PRIVATE, 2)` until [[mutex_unlock]] wakes it. See [[thread.inc#The mutex]].

## See also
- [[mutex_unlock]], [[mutex_trylock]], [[atomic_inc]]
- [[thread.inc]], [[LOCK]], [[CMPXCHG]], [[XCHG]]
