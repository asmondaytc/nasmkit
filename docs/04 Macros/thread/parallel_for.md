---
tags: [macro, layer/thread]
layer: "[[thread.inc]]"
---
# parallel_for

Call `FUNC(i, CTX)` for every `i` from 0 to `N`-1, spread over several threads (one per CPU unless you say otherwise), and return when every call has finished. The simplest way to use all the cores.

## Syntax
```nasm
parallel_for N, FUNC, CTX
parallel_for N, FUNC, CTX, THREADS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `N` | how many calls: `i` runs from 0 to `N`-1 | immediate, register, `qword [mem]` |
| `FUNC` | the function, called as `FUNC(i, CTX)` with the C calling convention (a [[proc]] with two arguments works) | label, register |
| `CTX` | any 64-bit value passed to every call, usually the address of the shared data | immediate, register, label, `qword [mem]` |
| `THREADS` | how many threads to use; 0 or left out = [[cpu_count]] | immediate, register, `qword [mem]` |

## Result
- Every `FUNC(i, CTX)` has been called exactly once and has returned. What the calls returned in `rax` is ignored: they put their results in memory.
- `rax` = the number of threads that did the work, the calling thread included: the smaller of `THREADS` (or [[cpu_count]]), `N` and 64; 1 when `N` is 0. If a thread cannot be started the others do its share.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp
- `FUNC` must keep rbx, rbp and r12–r15 (a `proc` with `uses` does); it is called with the stack 16-byte aligned.

## Example
```nasm
; parallel_for.asm - add up 10 million numbers on every CPU
%include "fmt.inc"
%include "heap.inc"
%include "thread.inc"

%define N      10000000
%define CHUNK  100000                   ; numbers per piece: N / CHUNK pieces

section .bss
data:  resq 1                           ; the numbers
total: resq 1                           ; the sum, built with atomic_add

section .text
global _start

; add_chunk(i, ctx): add up piece i, then add that to the total once
proc add_chunk, i, ctx
    mov rsi, [data]
    imul rcx, [i], CHUNK                ; first index
    lea rdx, [rcx + CHUNK]              ; one past the last
    xor eax, eax
    .while rcx < rdx
        add rax, [rsi + rcx*8]
        inc rcx
    .endw
    atomic_add total, rax               ; one locked add per piece, not per number
endproc

_start:
    mem_alloc N * 8
    .if rax == 0
        fail "out of memory"
    .endif
    mov [data], rax
    xor ecx, ecx
    .while rcx < N                      ; data[i] = i
        mov [rax + rcx*8], rcx
        inc rcx
    .endw
    parallel_for N / CHUNK, add_chunk, 0
    mov rbx, rax
    mov rax, N
    imul rax, rax, N - 1
    shr rax, 1                          ; 0 + 1 + ... + N-1 = N(N-1)/2
    print "sum %d (expected %d), %d threads\n", qword [total], rax, rbx
    sys_exit 0
```
```text
sum 49999995000000 (expected 49999995000000), 12 threads
```
The 10 million numbers are cut into 100 pieces; each call adds up one piece and adds that to the total with one [[atomic_add]]. On a 12-thread machine 12 threads share the 100 pieces.

## Notes
- **The calls run at the same time, in any order.** `FUNC` may read shared data freely, but anything two calls write must be either their own (a slot indexed by `i`, as `answers[i]`) or updated atomically ([[atomic_add]], [[atomic_inc]], [[atomic_cas]]) or under a [[mutex_lock]].
- **Make the pieces the right size.** The threads take indexes one at a time with one locked instruction each, so a call should do at least some microseconds of work: give it a range (`i * CHUNK` to `(i+1) * CHUNK`), not one tiny item. But keep many more pieces than threads, so a thread that finishes early can take another piece and nobody waits for one long last piece. The measurements are in [[Recipe - Use All CPU Cores#Choosing the piece size]].
- **Add results up per piece,** not per item: a sum kept in a register and added to the total once (as above) is fast; an `atomic_add` for every number makes the threads fight over one cache line.
- **The calling thread works too** and the helper threads are joined before it returns, so the results are complete and visible when `parallel_for` returns.
- **It starts new threads every time** (about 25 µs each). Fine for work of a millisecond or more; for many tiny loops, do more per `parallel_for`.
- `parallel_for` may be called from inside `FUNC` (a nested one starts its own threads), and from several threads at once.
- The same rules as for [[thread_start]] apply to `FUNC`: no C library calls, and do not end the program in it.

## Under the hood
```nasm
    ; rdi = N, rsi = FUNC, rdx = CTX, rcx = THREADS
    call nk_parallel_for                ; lib/thread.asm
```
[[nk_parallel_for]] puts a small shared record on its stack: the next index, `N`, `FUNC`, `CTX`. It starts `THREADS - 1` threads with [[thread_start]], each running a loop that takes the next index with `lock xadd` (an atomic fetch-and-add) and calls `FUNC` until the index reaches `N`; the calling thread runs the same loop, then joins the others. Taking indexes one by one balances the work by itself: a thread that gets quick pieces simply takes more of them.

## See also
- [[thread_start]], [[cpu_count]], [[atomic_add]]
- [[thread.inc]], [[Recipe - Use All CPU Cores]]
