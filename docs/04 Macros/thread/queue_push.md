---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# queue_push

Add an item at the end of a work queue, and wake one thread that waits for one. Any thread may push: the main thread, a producer, or a worker that found more work.

## Syntax
```nasm
queue_push Q, ITEM
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `Q` | address of the `NkQueue` (set up with [[queue_init]]) | label, register, `qword [mem]` holding the address |
| `ITEM` | the item: any **nonzero** 64-bit value, usually the address of a `struc` describing the work | register, immediate, label, `qword [mem]` |

## Result
- `rax` = 0: the item is in the queue, and one thread waiting in [[queue_pop]] (if any) has been woken.
- `rax` = `-ENOMEM`: the queue was full and could not grow; the item was **not** added.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Items as pointers: each job is a `Job` on the heap that says which numbers to look at and has room for the answer. The queue carries the addresses; the workers write their results into the jobs; the main thread, which kept the addresses too, prints them in order at the end. The work is the Collatz problem: which start below 8 million needs the most steps of "halve it if even, else 3n + 1" to reach 1.

```nasm
; queue_push.asm - jobs as pointers: the longest Collatz chains, on all CPUs
%include "fmt.inc"
%include "heap.inc"
%include "thread.inc"

%define JOBS 8

struc Job                               ; one piece of work, on the heap
  .from:  resq 1                        ; look at from .. from + 999999
  .best:  resq 1                        ; result: the start with the most steps
  .steps: resq 1                        ;         and its number of steps
endstruc

section .bss
q:    resb NkQueue_size
jobs: resq JOBS                         ; the main thread keeps them too

section .text
global _start

; steps(n): rax = how many steps n takes to reach 1 (n/2 or 3n+1)
proc steps, n
    mov rcx, [n]
    xor eax, eax
    .while rcx != 1
        test cl, 1
        .if zero
            shr rcx, 1
        .else
            lea rcx, [rcx + rcx*2 + 1]
        .endif
        inc rax
    .endw
endproc

; worker(index, ctx): handle jobs until the queue is finished
proc worker, index, ctx
    uses rbx, r12, r13
    .next:
    queue_pop q
    jz .finished
    mov rbx, rax                        ; the Job
    mov r12, [rbx + Job.from]
    lea r13, [r12 + 1000000]
    .while r12 < r13
        invoke steps, r12
        .if rax > qword [rbx + Job.steps]
            mov [rbx + Job.steps], rax
            mov [rbx + Job.best], r12
        .endif
        inc r12
    .endw
    queue_done q
    jmp .next
    .finished:
endproc

_start:
    queue_init q
    xor ebx, ebx
    .while rbx < JOBS
        mem_alloc_zero Job_size
        .if rax == 0
            fail "out of memory"
        .endif
        mov [jobs + rbx*8], rax
        imul rcx, rbx, 1000000
        inc rcx                         ; 1, 1000001, 2000001 ...
        mov [rax + Job.from], rcx
        queue_push q, rax               ; the item is the Job's address
        .if rax != 0
            fail "queue_push: out of memory"
        .endif
        inc rbx
    .endw
    queue_close q
    parallel_for 4, worker, 0           ; four workers
    xor ebx, ebx
    .while rbx < JOBS
        mov rax, [jobs + rbx*8]
        print "%8d..: %7d takes %d steps\n", qword [rax + Job.from], \
              qword [rax + Job.best], qword [rax + Job.steps]
        mem_free qword [jobs + rbx*8]
        inc rbx
    .endw
    queue_free q
    sys_exit 0
```
```text
       1..:  837799 takes 524 steps
 1000001..: 1723519 takes 556 steps
 2000001..: 2298025 takes 559 steps
 3000001..: 3732423 takes 596 steps
 4000001..: 4723849 takes 586 steps
 5000001..: 5649499 takes 612 steps
 6000001..: 6649279 takes 664 steps
 7000001..: 7332399 takes 615 steps
```

## Notes
- **Never push 0.** [[queue_pop]] returns 0 to say "finished", so a 0 item would stop the thread that takes it, and since that item is never done, the queue would never finish for the others.
- **Pointers as items:** the usual way to hand over more than 8 bytes. Who frees the memory is up to you: here the main thread, after all workers are done; in a walk such as [[dir_walk_parallel]]'s the worker frees each item when it has handled it.
- **Push before [[queue_close]]** from outside. A worker that is handling an item may push at any time before its [[queue_done]].
- **Growth:** the ring starts with room for 64 items (allocated by the first push) and doubles when full, moving the items into the new block; it never shrinks until [[queue_free]]. Eight bytes per waiting item: a million waiting items take 8 MiB.
- **Cost:** one [[mutex_lock]] and [[mutex_unlock]] of the queue per push, plus a system call to wake a thread when one is waiting. Give each item at least some microseconds of work; for many tiny items, push a pointer to a batch of them.
- On `-ENOMEM` the queue is unchanged and still works: you may report it, handle the item yourself, or give up.

## Under the hood
```nasm
    ; rdi = Q, rsi = ITEM
    call nk_queue_push                  ; lib/queue.asm
```
[[nk_queue_push]] locks the queue's mutex, grows the ring if `count` = `cap` (a block twice as big from [[mem_alloc]], the items copied to its start in order, the old block freed), stores the item at `(head + count) mod cap`, and adds 1 to `count` and to `pending`. If `waiters` is not 0 it calls [[cond_signal]] on the queue's condition; then it unlocks. Counting the waiters saves the wake-up system call while all workers are busy.

## See also
- [[queue_pop]], [[queue_done]], [[queue_init]]
- [[thread.inc]]
