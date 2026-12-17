---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# cond_wait

Sleep until another thread says that something changed: unlock the mutex `M`, wait for a [[cond_signal]] or [[cond_broadcast]] on the condition `C`, and lock `M` again before returning. The way for a thread to wait for a state ("the box is full", "a place is free") without spinning.

## Syntax
```nasm
cond_wait C, M
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `C` | address of the condition: a **dword** that starts as 0 (`cnd: resd 1`) | label, register, `qword [mem]` holding the address |
| `M` | address of the mutex that protects the state you wait for; the calling thread **must hold it** | label, register, `qword [mem]` holding the address |

## Result
- The thread slept until `C` was signalled (or woke for no reason: see the notes), and holds `M` again.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A box that holds one number. The main thread puts numbers in, a consumer thread takes them out. Each side waits for the other with its own condition: the consumer for `filled`, the producer for `emptied`. The state itself (`box`) is read and changed only while `mtx` is held.

```nasm
; cond_wait.asm - pass numbers from one thread to another through a one-slot box
%include "fmt.inc"
%include "thread.inc"

section .bss
box:     resq 1                         ; the number in the box, 0 = empty
mtx:     resd 1                         ; protects box
filled:  resd 1                         ; condition: a number was put in
emptied: resd 1                         ; condition: the box was emptied

section .text
global _start

; consumer(arg): take numbers out of the box until it holds -1
proc consumer, arg
    uses rbx
    .while 1
        mutex_lock mtx
        .while qword [box] == 0         ; empty: sleep until it is filled,
            cond_wait filled, mtx       ; and look again (a loop, not an .if)
        .endw
        mov rbx, [box]
        mov qword [box], 0
        mutex_unlock mtx
        cond_signal emptied             ; the producer may put the next one
        .break rbx == -1
        print "consumer got %d\n", rbx
    .endw
endproc

; put(n): wait until the box is empty, then put n in it
proc put, n
    mutex_lock mtx
    .while qword [box] != 0
        cond_wait emptied, mtx
    .endw
    mov rax, [n]
    mov [box], rax
    mutex_unlock mtx
    cond_signal filled
endproc

_start:
    thread_start consumer, 0
    mov r12, rax
    mov ebx, 1
    .while rbx <= 5
        imul rax, rbx, 100
        invoke put, rax
        inc rbx
    .endw
    invoke put, -1                      ; "no more"
    thread_join r12
    print "both threads done\n"
    sys_exit 0
```
```text
consumer got 100
consumer got 200
consumer got 300
consumer got 400
consumer got 500
both threads done
```

## Notes
- **Always wait in a loop that checks the state:**
  ```nasm
      mutex_lock mtx
      .while qword [box] == 0         ; not .if
          cond_wait filled, mtx
      .endw
      ; here box != 0, and mtx is held
  ```
  `cond_wait` can return although nothing changed (it is woken by a signal meant for another waiter, or by a signal from the kernel), and when several threads wait, another one may have taken what you were woken for. The loop handles both.
- **Change the state only while holding the mutex**, then signal (before or after [[mutex_unlock]]: both work). A change made without the mutex can fall between a waiter's check and its sleep, and that waiter then sleeps through it.
- **A condition has no memory.** A [[cond_signal]] when nobody waits does nothing; it is not saved for the next `cond_wait`. That is why the waiter looks at the state first and waits only if it has to: the state, not the signal, is what counts.
- **The mutex must be held**, by this thread. `cond_wait` unlocks it as its first step; called without it, it releases a lock that someone else may hold.
- Use one mutex with a condition (several conditions may share one mutex, as `filled` and `emptied` above). Like a mutex, a condition is a dword set to 0 and needs no set-up and no clean-up.
- For the most common use, threads taking work from a list, the work queue ([[queue_pop]] and its family) does all of this for you.

## Under the hood
```nasm
    ; rdi = C, rsi = M
    call nk_cond_wait                   ; lib/queue.asm
```
The condition is a sequence number. [[nk_cond_wait]] reads it while the mutex is still held, unlocks the mutex, and calls `futex(C, FUTEX_WAIT_PRIVATE, number)`: the kernel puts the thread to sleep only if `C` still holds that number. [[cond_signal]] and [[cond_broadcast]] add 1 to it (`lock inc`) before they wake anyone, so a signal that comes between the unlock and the sleep changes the number, and the `futex` call returns at once instead of sleeping through it. After waking, `cond_wait` locks the mutex again with [[mutex_lock]]. It is the classic futex condition variable, without the extra bookkeeping of `pthread_cond_wait`.

## See also
- [[cond_signal]], [[cond_broadcast]], [[mutex_lock]], [[mutex_unlock]]
- [[queue_pop]]: a work queue built on these
- [[thread.inc]]
