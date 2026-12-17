---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# queue_init

Set up a work queue: an `NkQueue` that several threads can push items to and take items from, and that knows when all the work is finished. `queue_init` makes it empty and open.

## Syntax
```nasm
queue_init Q
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `Q` | address of `NkQueue_size` bytes of memory for the queue (`q: resb NkQueue_size` in `.bss`, a [[local]], or a heap block) | label, register, `qword [mem]` holding the address |

## Result
- The queue is empty and open: [[queue_pop]] waits for items until [[queue_close]] has been called and every item is done.
- No memory is allocated yet; the first [[queue_push]] does that.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
The plain producer and consumers: four threads wait for numbers, the main thread pushes a million of them and closes the queue, and each consumer stops when [[queue_pop]] says the work is finished. Each consumer adds up in registers and adds its sum to the total once.

```nasm
; queue_init.asm - one producer, four consumers, a million numbers
%include "fmt.inc"
%include "thread.inc"

section .bss
q:       resb NkQueue_size              ; the queue
handles: resq 4
sum:     resq 1                         ; what the consumers added up
taken:   resq 1                         ; how many items they took

section .text
global _start

; consumer(arg): take numbers until the queue says the work is finished
proc consumer, arg
    uses rbx, r12
    xor ebx, ebx                        ; this thread's own sum ...
    xor r12d, r12d                      ; ... and count
    .loop:
    queue_pop q                         ; rax = an item; 0 (ZF) = finished
    jz .finished
    add rbx, rax
    inc r12
    queue_done q                        ; this item is handled
    jmp .loop
    .finished:
    atomic_add sum, rbx                 ; once per thread
    atomic_add taken, r12
endproc

_start:
    queue_init q
    xor ebx, ebx
    .while rbx < 4
        thread_start consumer, 0        ; they wait in queue_pop at first
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    mov ebx, 1
    .while rbx <= 1000000
        queue_push q, rbx
        inc rbx
    .endw
    queue_close q                       ; that was all
    xor ebx, ebx
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
    print "%d items taken, sum %d\n", qword [taken], qword [sum]
    queue_free q
    sys_exit 0
```
```text
1000000 items taken, sum 500000500000
```

## Notes
- **The life of a queue:** `queue_init`; [[queue_push]] the work (from the main thread, from the workers, or both); [[queue_close]] once nothing more comes from outside; the workers loop `queue_pop` / handle the item / [[queue_done]] until `queue_pop` gives 0; [[queue_free]] when no thread uses it any more.
- **Who may push:** anyone, at any time until the work is finished. A worker that discovers new work while handling an item (the subfolders of a folder, the next moves of a game position) pushes it before its [[queue_done]], and the queue goes on: see [[queue_done]] for such work that feeds itself.
- **Items are nonzero qwords:** numbers, or more often pointers to a `struc` describing a piece of work ([[queue_push]]).
- **Order:** first in, first out. With several consumers, items are *taken* in order but may be *finished* in any order.
- **Where the queue lives:** anywhere that outlives every thread using it. A [[local]] works in a function that waits for its threads before it returns ([[queue_free]] shows one).
- Do not call `queue_init` on a queue that is in use or still holds memory: free it first, or its ring is lost.
- **Queue or [[parallel_for]]?** When the pieces are known in advance and numbered 0 to N-1, `parallel_for` alone is simpler and faster (no lock per item). The queue is for work that arrives while the threads run: produced by another thread, read from input, or found by the work itself. See [[thread.inc#The work queue]].

## Under the hood
```nasm
    ; rdi = Q
    call nk_queue_init                  ; lib/queue.asm
```
[[nk_queue_init]] clears the 64 bytes of the `NkQueue` with `rep stosq` and sets `pending` to 1. The structure (in [[thread.inc]]):

| Field | Size | |
|---|---|---|
| `.lock` | dword | the queue's mutex (first, so `Q` is also the mutex's address) |
| `.cond` | dword | condition for [[cond_wait]] / [[cond_signal]] |
| `.waiters` | dword | threads sleeping in `queue_pop` |
| `.buf`, `.cap` | qwords | the ring of items on the heap and its size (a power of 2) |
| `.head`, `.count` | qwords | the oldest item's slot, and how many are in the ring |
| `.pending` | qword | items pushed and not yet done, plus 1 until [[queue_close]] |

`pending` is what makes the end detectable: it reaches 0 only when the queue is closed **and** every item ever pushed has been through [[queue_done]].

## See also
- [[queue_push]], [[queue_pop]], [[queue_done]], [[queue_close]], [[queue_free]]
- [[parallel_for]], [[Recipe - Use All CPU Cores#Method 3: a work queue]]
- [[thread.inc]]
