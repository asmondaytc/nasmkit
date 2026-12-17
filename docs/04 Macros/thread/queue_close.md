---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# queue_close

Tell the work queue that no more items will come from outside. Once the items already in it (and those the workers push while handling them) are done, [[queue_pop]] returns 0 and the workers can stop.

## Syntax
```nasm
queue_close Q
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `Q` | address of the `NkQueue` | label, register, `qword [mem]` holding the address |

## Result
- The queue is closed. If no item is pending at that moment (nothing was pushed, or all is already done), it is finished at once and every thread waiting in [[queue_pop]] wakes and gets 0.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Three producer threads and four consumers on one queue. The queue may only be closed when the last producer has pushed its last item, so the main thread joins the producers first, then closes, then waits for the consumers.

```nasm
; queue_close.asm - three producers, four consumers: close after the last push
%include "fmt.inc"
%include "thread.inc"

section .bss
q:         resb NkQueue_size
producers: resq 3
consumers: resq 4
sum:       resq 1
taken:     resq 1

section .text
global _start

; producer(k): push k*1000000 + 1 .. k*1000000 + 100000
proc producer, k
    uses rbx, r12
    imul rbx, [k], 1000000
    lea r12, [rbx + 100000]
    .while rbx < r12
        inc rbx
        queue_push q, rbx
    .endw
endproc

proc consumer, arg
    .next:
    queue_pop q
    jz .finished
    atomic_add sum, rax
    atomic_inc taken
    queue_done q
    jmp .next
    .finished:
endproc

_start:
    queue_init q
    xor ebx, ebx
    .while rbx < 4
        thread_start consumer, 0
        mov [consumers + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 3
        thread_start producer, rbx
        mov [producers + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx                        ; every producer has finished ...
    .while rbx < 3
        thread_join qword [producers + rbx*8]
        inc rbx
    .endw
    queue_close q                       ; ... so now, once
    xor ebx, ebx
    .while rbx < 4
        thread_join qword [consumers + rbx*8]
        inc rbx
    .endw
    print "%d items taken, sum %d\n", qword [taken], qword [sum]
    queue_free q
    sys_exit 0
```
```text
300000 items taken, sum 315000150000
```

## Notes
- **Exactly once**, by one thread, after the last push from outside. Several producers: close after all of them are finished (join them, or let each count down a shared counter with [[atomic_add]] and let the one that reaches 0 close).
- **Without it the workers never stop:** [[queue_pop]] keeps waiting for the items that might still come.
- **Twice is a bug:** the second call counts as a [[queue_done]] for an item that was never popped, and the queue can finish while work is still being handled.
- **Workers may still push after the close**, while they handle an item (work that feeds itself, see [[queue_done]]). Only pushes from outside, by threads that are not handling an item, must come before it.
- Closing early is the usual pattern for self-feeding work: push the first item(s), close at once, and start the workers.

## Under the hood
```nasm
    ; rdi = Q
    call nk_queue_close                 ; lib/queue.asm
```
[[nk_queue_close]] and [[nk_queue_done]] are one routine (two labels on the same code): lock, subtract 1 from `pending`, broadcast on the queue's condition if it reached 0 and threads are waiting, unlock. [[queue_init]] starts `pending` at 1, a share held by "the outside" until `queue_close` gives it back.

## See also
- [[queue_init]], [[queue_pop]], [[queue_done]]
- [[thread.inc]]
