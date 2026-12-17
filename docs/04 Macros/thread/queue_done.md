---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# queue_done

Tell the work queue that an item taken with [[queue_pop]] has been fully handled. When this was the last piece of work (the queue is closed and nothing else is pending), every thread waiting in `queue_pop` is woken and gets 0.

## Syntax
```nasm
queue_done Q
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `Q` | address of the `NkQueue` | label, register, `qword [mem]` holding the address |

## Result
- The queue counts one item less as pending. If that was the last (the queue is closed, no item waits, none is being handled), the queue is finished and all threads waiting in [[queue_pop]] wake up and return 0.
- No value is returned in a register.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Work that feeds itself: the number of ways to place 10 queens on a 10 × 10 chessboard so that none attacks another. An item is a board with the first rows filled; handling it pushes one new board for each square of the next row where a queen can go, and counts the boards that are full. The queue starts with one item, the empty board, and is closed at once: from then on all the work comes from the workers themselves. Nobody knows in advance how many boards there will be; the queue knows when there are none left.

```nasm
; queue_done.asm - count the solutions of the 10 queens puzzle on all CPUs.
;   Each item is a board with some queens placed; handling it pushes one new
;   item per square where the next queen can go. queue_done comes after
;   those pushes, so the queue knows that more work is on the way.
%include "fmt.inc"
%include "thread.inc"

%define N     10
%define MASK  ((1 << N) - 1)
; an item, in one qword: bits 0-15 = queens placed + 1 (never 0),
; 16-31 = columns taken, 32-47 and 48-63 = squares attacked along the two
; diagonals in the next row

section .bss
work:      resb NkQueue_size
solutions: resq 1
boards:    resq 1                       ; items handled

section .text
global _start

; solver(index, ctx): one per thread, until no board is left anywhere
proc solver, index, ctx
    uses rbx, r12, r13, r14, r15
    .next:
    queue_pop work
    jz .finished
    mov rbx, rax
    atomic_inc boards
    .if bx == N + 1                     ; all N queens placed
        atomic_inc solutions
    .else
        mov r12, rbx
        shr r12, 16
        and r12, 0xffff                 ; columns
        mov r13, rbx
        shr r13, 32
        and r13, 0xffff                 ; diagonal one way
        mov r14, rbx
        shr r14, 48                     ; the other way
        mov r15, r12
        or r15, r13
        or r15, r14
        not r15
        and r15, MASK                   ; free squares in this row
        .while r15 != 0
            mov rcx, r15
            neg rcx
            and rcx, r15                ; the lowest free square
            xor r15, rcx
            movzx eax, bx
            inc eax                     ; one queen more
            mov rdx, r12
            or rdx, rcx
            shl rdx, 16
            or rax, rdx
            mov rdx, r13
            or rdx, rcx
            shl rdx, 1
            and rdx, MASK
            shl rdx, 32
            or rax, rdx
            mov rdx, r14
            or rdx, rcx
            shr rdx, 1
            shl rdx, 48
            or rax, rdx
            queue_push work, rax
        .endw
    .endif
    queue_done work                     ; after the pushes, never before
    jmp .next
    .finished:
endproc

_start:
    queue_init work
    queue_push work, 1                  ; the empty board
    queue_close work                    ; nothing more from outside
    cpu_count
    parallel_for rax, solver, 0, rax    ; one solver per CPU
    print "%d queens: %d solutions, %d boards looked at\n", N, \
          qword [solutions], qword [boards]
    queue_free work
    sys_exit 0
```
```text
10 queens: 724 solutions, 35539 boards looked at
```

## Notes
- **Push first, then `queue_done`.** While an item is being handled it counts as pending, so the queue cannot finish. Its new items are pending from the moment they are pushed. Done in this order, there is no instant where the count is 0 while work remains. Calling `queue_done` before the pushes could let the other threads see "finished" too early.
- **Exactly once per item** taken with [[queue_pop]]: never for the 0 that means "finished", never twice. Too few and the queue never finishes (the workers wait for ever); too many and it finishes while work is left.
- **Free or reuse the item first** if it is a heap block: after `queue_done` nothing in the queue refers to it.
- This is how [[dir_walk_parallel]] works: an item is a directory to read; reading it pushes its subdirectories, then `queue_done`. The walk ends when no directory waits and none is being read.
- The order of the work is breadth first (first in, first out), so a wide tree can have many items waiting at once: memory grows with the widest level, 8 bytes per item in the queue plus whatever the items point to.

## Under the hood
```nasm
    ; rdi = Q
    call nk_queue_done                  ; lib/queue.asm
```
[[nk_queue_done]] locks the queue's mutex and subtracts 1 from `pending`. If it reaches 0 and threads are waiting (`waiters` > 0), it wakes them all with [[cond_broadcast]]; then it unlocks. [[queue_close]] is the very same routine: closing gives up the 1 that [[queue_init]] put into `pending` for the producer.

## See also
- [[queue_pop]], [[queue_push]], [[queue_close]]
- [[dir_walk_parallel]]
- [[thread.inc]]
