---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# queue_free

Give a work queue's memory (its ring of items) back to the heap, and clear the `NkQueue`. Call it when no thread uses the queue any more.

## Syntax
```nasm
queue_free Q
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `Q` | address of the `NkQueue` | label, register, `qword [mem]` holding the address |

## Result
- The ring is freed with [[mem_free]] (if one was ever allocated) and all `NkQueue_size` bytes are set to 0.
- The memory of `Q` itself is yours: it is not freed. [[queue_init]] can set it up again for new work.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A function that keeps its queue in a [[local]] variable: it fills the queue, lets four threads of [[parallel_for]] empty it (the queue's address is the `CTX` they all get), and frees the ring before it returns. `parallel_for` returns only when every worker is done, so nothing uses the queue after that.

```nasm
; queue_free.asm - a queue on the stack, freed before the function returns
%include "fmt.inc"
%include "thread.inc"

section .bss
total: resq 1                           ; the sum (atomic_add)

section .text
global _start

; adder(index, ctx): ctx = the queue; add its items to total
proc adder, index, ctx
    uses rbx
    mov rbx, [ctx]
    .next:
    queue_pop rbx
    jz .finished
    atomic_add total, rax
    queue_done rbx
    jmp .next
    .finished:
endproc

; sum_to(n): rax = 1 + 2 + ... + n, added up by 4 threads through a queue
proc sum_to, n
    uses rbx, r12
    local q:NkQueue_size                ; the queue lives in this frame
    lea rbx, [q]
    mov qword [total], 0
    queue_init rbx
    mov r12d, 1
    .while r12 <= qword [n]
        queue_push rbx, r12
        inc r12
    .endw
    queue_close rbx
    parallel_for 4, adder, rbx          ; ctx = the queue's address
    queue_free rbx                      ; its ring goes back to the heap
    mov rax, [total]
endproc

_start:
    invoke sum_to, 1000
    print "1 + ... + 1000 = %d\n", rax
    invoke sum_to, 100000
    print "1 + ... + 100000 = %d\n", rax
    sys_exit 0
```
```text
1 + ... + 1000 = 500500
1 + ... + 100000 = 5000050000
```

## Notes
- **Only when no thread uses it:** after [[thread_join]] of every worker, or after [[parallel_for]] returned. A worker still inside [[queue_pop]] would read freed memory.
- **Items are not freed.** If they are pointers to heap blocks, those belong to you; a finished queue holds no items anyway.
- After `queue_free` the cleared queue is "finished" ([[queue_pop]] returns 0 at once), but do not rely on that: call [[queue_init]] before using it again.
- Not calling it leaks the ring, which matters only for queues made again and again (in a function called many times, as above).

## Under the hood
```nasm
    ; rdi = Q
    call nk_queue_free                  ; lib/queue.asm
```
[[nk_queue_free]] passes the `.buf` pointer to [[nk_mem_free]] if it is not 0, then clears the 64 bytes with `rep stosq`.

## See also
- [[queue_init]], [[mem_free]], [[local]]
- [[thread.inc]]
