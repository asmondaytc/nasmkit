---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# cond_signal

Wake **one** thread that sleeps in [[cond_wait]] on the condition `C`. Use it when one waiter can make use of the change (one item was added, one place became free).

## Syntax
```nasm
cond_signal C
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `C` | address of the condition (a dword) | label, register, `qword [mem]` holding the address |

## Result
- If threads wait on `C`, one of them wakes up (which one is not defined). If none waits, nothing happens.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A counting semaphore: six threads, but only two at a time may be in the busy part (think of two download slots). `free` counts the places left; a thread that finds none waits on `freed`. Each thread that leaves frees one place, so it wakes one waiter.

```nasm
; cond_signal.asm - six threads, but at most two at a time in the busy part
%include "fmt.inc"
%include "thread.inc"
%include "time.inc"

section .data
free:    dq 2                           ; places left (a counting semaphore)

section .bss
handles: resq 6
inside:  resq 1                         ; threads in the busy part now
most:    resq 1                         ; the most there ever were
mtx:     resd 1                         ; protects free, inside, most
freed:   resd 1                         ; condition: a place became free

section .text
global _start

proc worker, arg
    mutex_lock mtx                      ; take a place
    .while qword [free] == 0
        cond_wait freed, mtx
    .endw
    dec qword [free]
    inc qword [inside]
    mov rax, [inside]
    .if rax > qword [most]
        mov [most], rax
    .endif
    mutex_unlock mtx

    sleep_ms 20                         ; the busy part

    mutex_lock mtx                      ; give the place back
    inc qword [free]
    dec qword [inside]
    mutex_unlock mtx
    cond_signal freed                   ; one place: wake one waiter
endproc

_start:
    xor ebx, ebx
    .while rbx < 6
        thread_start worker, 0
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 6
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
    print "6 threads done, at most %d in the busy part at once\n", qword [most]
    sys_exit 0
```
```text
6 threads done, at most 2 in the busy part at once
```

## Notes
- **Change the state first, under the mutex, then signal.** The woken thread checks the state again in its `.while` loop, so it must already see the change.
- **Signalling with the mutex held or after unlocking it** are both correct. After unlocking (as above) is slightly faster: the woken thread does not wake only to find the mutex still taken.
- **One or all?** `cond_signal` is right when every waiter waits for the same thing and one change helps exactly one of them. When the change concerns everyone ("finished", "the gate is open"), or when waiters wait for different things on one condition, use [[cond_broadcast]]: a single signal may wake a thread that cannot use it, and the one that could keeps sleeping.
- **No waiter, no effect:** the signal is not stored. Waiters must check the state before they wait (see [[cond_wait]]).
- Costs one atomic instruction and one system call. A program that signals very often can count its waiters under the mutex and signal only when there are some, as [[queue_push]] does.

## Under the hood
```nasm
    ; rdi = C
    call nk_cond_signal                 ; lib/queue.asm
```
[[nk_cond_signal]] adds 1 to the condition's sequence number with `lock inc`, then calls `futex(C, FUTEX_WAKE_PRIVATE, 1)`, which wakes at most one thread sleeping on that address. Changing the number first is what makes a waiter that is just about to sleep return at once (see [[cond_wait#Under the hood]]).

## See also
- [[cond_wait]], [[cond_broadcast]], [[mutex_lock]]
- [[thread.inc]]
