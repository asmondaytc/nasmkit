---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# queue_pop

Take the oldest item from a work queue. If the queue is empty but work is still going on, sleep until an item arrives; if all the work is finished, return 0. The heart of every worker loop.

## Syntax
```nasm
queue_pop Q
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `Q` | address of the `NkQueue` | label, register, `qword [mem]` holding the address |

## Result
- `rax` = the oldest item, now taken out of the queue. Handle it, then call [[queue_done]].
- `rax` = 0 when the queue is **finished**: [[queue_close]] has been called and every item pushed has been through [[queue_done]]. From then on every `queue_pop` returns 0 at once.
- **ZF** is set from `rax` (the macro ends with `test rax, rax`), so `jz` can follow directly.
- While the queue is empty and not finished, the thread sleeps (no CPU time) until a [[queue_push]] or the end.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
One consumer, started before there is anything to take: it sleeps in `queue_pop` and wakes for each item the main thread pushes, 100 ms apart. When the main thread closes the queue, the consumer's last `queue_pop` returns 0.

```nasm
; queue_pop.asm - a consumer that waits for items as they come
%include "fmt.inc"
%include "thread.inc"
%include "time.inc"

section .bss
q:     resb NkQueue_size
start: resq 1                           ; time_mono at the start

section .text
global _start

; ms: rax = milliseconds since the start
proc ms
    time_mono
    sub rax, [start]
    xor edx, edx
    mov ecx, 1000000
    div rcx
endproc

proc consumer, arg
    uses rbx
    .next:
    queue_pop q                         ; sleeps while the queue is empty
    jz .finished
    mov rbx, rax
    invoke ms
    print "%4d ms: got item %d\n", rax, rbx
    queue_done q
    jmp .next
    .finished:
    invoke ms
    print "%4d ms: queue_pop gave 0: finished\n", rax
endproc

_start:
    time_mono
    mov [start], rax
    queue_init q
    thread_start consumer, 0
    mov r12, rax
    mov ebx, 1
    .while rbx <= 3
        sleep_ms 100                    ; an item every 100 ms
        queue_push q, rbx
        inc rbx
    .endw
    sleep_ms 100
    queue_close q                       ; ends the consumer's wait
    thread_join r12
    queue_free q
    sys_exit 0
```
```text
 100 ms: got item 1
 200 ms: got item 2
 300 ms: got item 3
 400 ms: queue_pop gave 0: finished
```

## Notes
- **The worker loop:**
  ```nasm
      .next:
      queue_pop q
      jz .finished                    ; 0: all work done, by every thread
      ; ... handle the item in rax (push more items if you find more work) ...
      queue_done q
      jmp .next
      .finished:
  ```
  A plain label loop reads best here; a `.while` would need the item tested twice.
- **0 means "finished for everyone"**, not "empty right now". A queue that is empty while another thread is still handling an item is not finished: that thread may push more. `queue_pop` waits in that case, and returns 0 only when nothing can come any more.
- **Every item taken needs one [[queue_done]].** Forgetting it means the queue is never finished, and every worker waits in `queue_pop` for ever.
- **A queue that is never closed** never finishes either: the workers wait for more items. [[queue_close]] is part of the set-up.
- Items come out in the order they were pushed. With several consumers each item goes to exactly one of them.
- The thread sleeps on the queue's condition with [[cond_wait]]; the wait does not use the CPU.

## Under the hood
```nasm
    ; rdi = Q
    call nk_queue_pop                   ; lib/queue.asm
    test rax, rax
```
[[nk_queue_pop]] locks the queue's mutex. If `count` > 0 it takes the item at `head`, moves `head` on (modulo the ring size), and unlocks. If the queue is empty and `pending` is 0, it unlocks and returns 0. Otherwise it adds 1 to `waiters`, calls [[cond_wait]] on the queue's condition (which unlocks the mutex while it sleeps), subtracts 1 again and looks once more: the usual loop around a condition.

## See also
- [[queue_done]], [[queue_push]], [[queue_close]]
- [[cond_wait]]
- [[thread.inc]]
