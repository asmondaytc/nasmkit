---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# mutex_unlock

Release a lock taken with [[mutex_lock]] or [[mutex_trylock]], and wake one thread that waits for it.

## Syntax
```nasm
mutex_unlock M
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of the mutex (a dword) | label, register, `qword [mem]` holding the address |

## Result
- `M` is free (0). If a thread was waiting for it, one waiting thread is woken and takes it.
- Everything this thread wrote before `mutex_unlock` is seen by the next thread that takes `M`.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A work queue: the job numbers are in a [[vec.inc|Vec]], and four threads take them one by one until it is empty. The Vec is shared, so every [[vec_pop]] happens under the lock; the work itself (counting primes, slowly) does not.

```nasm
; mutex_unlock.asm - a work queue: four threads take jobs from one Vec
%include "fmt.inc"
%include "vec.inc"
%include "thread.inc"

%define JOBS 8

section .bss
queue:   resb Vec_size                  ; job numbers still to do
qlock:   resd 1                         ; guards queue
answers: resq JOBS                      ; one slot per job: no lock needed
done_by: resq 4                         ; jobs each worker did
handles: resq 4

section .text
global _start

; next_job: rax = a job number, or -1 when the queue is empty
proc next_job
    uses rbx
    mutex_lock qlock
    mov rbx, -1
    vec_pop queue                       ; rax = address of the last item, or 0
    .if rax != 0
        mov rbx, [rax]                  ; read it while we still hold the lock
    .endif
    mutex_unlock qlock
    mov rax, rbx
endproc

; primes_below(n): count them by trial division (slow on purpose)
proc primes_below, n
    xor eax, eax
    mov rsi, 2
    .while rsi < qword [n]
        mov rdi, 2
        .while 1
            mov rcx, rdi
            imul rcx, rdi
            .if rcx > rsi               ; no divisor up to the square root
                inc rax
                .break
            .endif
            mov r8, rax
            mov rax, rsi
            xor edx, edx
            div rdi
            mov rax, r8
            .break rdx == 0         ; a divisor: not prime
            inc rdi
        .endw
        inc rsi
    .endw
endproc

; worker(w): take jobs until the queue is empty
proc worker, w
    uses rbx
    .while 1
        invoke next_job
        .break rax < 0
        mov rbx, rax
        lea rax, [rbx + 1]
        imul rax, rax, 100000
        invoke primes_below, rax
        mov [answers + rbx*8], rax
        mov rcx, [w]
        inc qword [done_by + rcx*8]     ; only this worker writes this slot
    .endw
endproc

_start:
    vec_init queue, 8
    mov rbx, JOBS - 1
    .while rbx >= 0                     ; pushed backwards: job 0 is popped first
        vec_push queue, rbx
        dec rbx
    .endw
    xor ebx, ebx
    .while rbx < 4
        thread_start worker, rbx
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    xor r12d, r12d
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        add r12, [done_by + rbx*8]
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < JOBS
        lea rax, [rbx + 1]
        imul rax, rax, 100000
        print "primes below %7d: %d\n", rax, qword [answers + rbx*8]
        inc rbx
    .endw
    print "%d jobs done by 4 workers\n", r12
    sys_exit 0
```
```text
primes below  100000: 9592
primes below  200000: 17984
primes below  300000: 25997
primes below  400000: 33860
primes below  500000: 41538
primes below  600000: 49098
primes below  700000: 56543
primes below  800000: 63951
8 jobs done by 4 workers
```
Which worker did which jobs changes from run to run; the answers do not, because each job writes its own slot of `answers` (no lock needed for that) and they are printed after all the threads are joined.

## Notes
- **Copy what you need before unlocking.** In `next_job` the item is read from the Vec while the lock is held: [[vec_pop]] returns the address of the item inside the Vec, and once the lock is released another thread may change the Vec.
- **Keep the value in a callee-saved register** across `mutex_unlock` (as `rbx` above): the macro clobbers `rax` and the other scratch registers like every macro.
- **Unlock on every way out** of the locked code: an early `return` or `.break` that skips `mutex_unlock` leaves the lock held, and every other thread waits for ever.
- Unlocking a mutex that is not held is not detected; it does no harm to `M` itself (it stays 0) but means two threads may think they hold it.

## Under the hood
```nasm
    ; rdi = M
    call nk_mutex_unlock                ; lib/mutex.asm
```
[[nk_mutex_unlock]] writes 0 with `xchg` and looks at the old value: 1 means nobody was waiting, and that is all (no system call); 2 means someone may be waiting, so it calls `futex(M, FUTEX_WAKE_PRIVATE, 1)` to wake one.

## See also
- [[mutex_lock]], [[mutex_trylock]], [[vec_pop]]
- [[queue_pop]]: a ready-made work queue, also for work that is added while the threads run
- [[thread.inc]]
