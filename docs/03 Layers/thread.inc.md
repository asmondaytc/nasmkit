---
tags: [layer]
---
# thread.inc

Threads, locks and atomic operations, with no C library: start a function in a new thread and wait for its result, spread a loop over every CPU, protect shared data with a mutex, let threads wait for each other with conditions, hand work to several threads through a work queue, and count or flag with atomic instructions.

```nasm
%include "thread.inc"
    thread_start work, rbx          ; rax = handle
    thread_join rax                 ; rax = what work returned
    parallel_for 1000, piece, ctx   ; piece(i, ctx) for i = 0 .. 999, on all CPUs
    mutex_lock mtx / mutex_unlock mtx
    cond_wait cnd, mtx / cond_signal cnd
    queue_push q, rax / queue_pop q / queue_done q
    atomic_add total, rax
```

## When to use it
When a program has work that can be cut into independent parts and one CPU is too slow: hashing or compressing many files, searching, number crunching, rendering. A modern machine has 4 to 32 CPUs, and a single-threaded program uses one. [[parallel_for]] is the easy way in (see [[Recipe - Use All CPU Cores]]); the work queue ([[queue_pop]]) is for work that is not known in advance, such as the folders of a tree that is being walked; [[thread_start]] and [[thread_join]] are for threads that each do something different, such as a worker that runs beside the main loop.

Not needed for waiting on several things at once (sockets, a terminal, child processes): `poll` in one thread does that with less trouble (see [[net.inc]], [[spawn.inc]]). Threads pay off for *computing* in parallel.

## What it includes and needs
- Includes [[syscalls.inc]] and [[io.inc]].
- Runtime: `lib/thread.asm`, `lib/mutex.asm` and `lib/queue.asm` in `libnasmkit.a`, linked automatically. Works in `_start` programs and in `main` (C library) programs alike. In a `main` program the threads that thread.inc starts ([[thread_start]], [[parallel_for]], the workers of [[dir_walk_parallel]]) must run nasmkit code and system calls only, never a C function; the main thread calls C as usual, also while they run (the tests run [[parallel_for]] on every CPU, with the heap, [[sprint]], atomics and a mutex in the threads, between `printf` and `malloc` calls of the main thread). See [[#What is safe in the library]].

## Macros
| Macro | Does | `rax` |
|---|---|---|
| [[thread_start]] `FUNC, ARG [, STACK]` | run `FUNC(ARG)` in a new thread | handle, or `-errno` |
| [[thread_join]] `H` | wait for it to end; free its stack | what `FUNC` returned |
| [[thread_id]] | the calling thread's id | id |
| [[cpu_count]] | CPUs this process may use | count |
| [[parallel_for]] `N, FUNC, CTX [, THREADS]` | `FUNC(i, CTX)` for `i` = 0 .. `N`-1 on several threads | threads used |
| [[mutex_lock]] `M` | wait for the lock and take it | — |
| [[mutex_trylock]] `M` | take it if free | 1 / 0 |
| [[mutex_unlock]] `M` | release it | — |
| [[cond_wait]] `C, M` | unlock `M`, sleep until `C` is signalled, lock `M` again | — |
| [[cond_signal]] `C` | wake one thread waiting on `C` | — |
| [[cond_broadcast]] `C` | wake all of them | — |
| [[queue_init]] `Q` | an empty, open work queue | — |
| [[queue_push]] `Q, ITEM` | add a nonzero qword at the end | 0, or `-ENOMEM` |
| [[queue_pop]] `Q` | take the oldest item; wait while there is none but work goes on | item, or 0 = finished (ZF set) |
| [[queue_done]] `Q` | a popped item is fully handled | — |
| [[queue_close]] `Q` | no more items from outside | — |
| [[queue_free]] `Q` | give its memory back | — |
| [[atomic_add]] `ADDR, N` | `[ADDR] += N`, indivisibly | value before |
| [[atomic_inc]] `ADDR` | `[ADDR] += 1`, indivisibly | value before |
| [[atomic_cas]] `ADDR, OLD, NEW` | if `[ADDR] == OLD`: `[ADDR] = NEW` | 1 / 0, `rdx` = value before |
| [[atomic_store]] `ADDR, N` | `[ADDR] = N` with a full barrier | — |

A mutex and a condition are dwords that start as 0 (`mtx: resd 1`); a queue is `NkQueue_size` bytes (`q: resb NkQueue_size`); the atomic macros work on 8-byte aligned qwords. All macros clobber rax, rcx, rdx, rsi, rdi, r8–r11 and keep rbx, rbp, r12–r15.

## A complete program
`lc` counts the lines of several files at once, one thread per file. Each thread writes its own slot of `lines` (no lock needed), adds its count to the total with [[atomic_add]] (one number: an atomic instruction is enough), and updates the "longest file" record, two numbers that must change together, under a mutex. The main thread joins them all before it prints anything, so the output is in argument order whatever order the threads finished in.

```nasm
; lc.asm - count the lines of several files at once, one thread per file
;   lc FILE...
%include "fmt.inc"
%include "file.inc"
%include "args.inc"
%include "thread.inc"

%define MAXF 64

section .bss
handles: resq MAXF
lines:   resq MAXF                      ; lines[i]: file i's count, or -errno
total:   resq 1                         ; all the lines (atomic_add)
best:    resq 1                         ; the longest file so far: its lines ...
best_i:  resq 1                         ; ... and its number (both under mtx)
mtx:     resd 1

section .text
global _start

; count(i): count the lines of argument i+1
proc count, i
    uses rbx, r12
    mov rax, [i]
    inc rax
    arg rax
    read_file rax
    mov rbx, [i]
    .if rax < 0
        mov [lines + rbx*8], rax        ; the error, for main to report
        return
    .endif
    mov r12, rax                        ; the data, rdx bytes
    xor eax, eax
    xor ecx, ecx
    .while rcx < rdx
        .if byte [r12 + rcx] == 10
            inc rax
        .endif
        inc rcx
    .endw
    mov [lines + rbx*8], rax            ; our own slot: no lock needed
    mov r12, rax
    atomic_add total, r12               ; one number: an atomic add is enough
    mutex_lock mtx                      ; two numbers that belong together
    .if r12 > qword [best]
        mov [best], r12
        mov [best_i], rbx
    .endif
    mutex_unlock mtx
    ; (the file's memory is freed when the program ends)
endproc

_start:
    args_init
    mov r12, [nk_argc]
    dec r12                             ; files given
    .if r12 == 0
        fail "usage: lc FILE..."
    .endif
    .if r12 > MAXF
        fail "lc: at most 64 files"
    .endif
    xor ebx, ebx
    .while rbx < r12
        thread_start count, rbx
        .if rax < 0
            die "lc: thread_start"
        .endif
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < r12                    ; wait for all, then print in order
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < r12
        lea rax, [rbx + 1]
        arg rax
        mov r13, rax
        mov rax, [lines + rbx*8]
        .if rax < 0
            eprint_lit "lc: "
            eprint_cstr r13
            eprint_lit ": "
            mov rax, [lines + rbx*8]
            eprint_errno
            eprint_lit 10
        .else
            print "%8d %s\n", rax, r13
        .endif
        inc rbx
    .endw
    mov rax, [best_i]
    inc rax
    arg rax
    print "%8d total; the longest is %s\n", qword [total], rax
    sys_exit 0
```
```text
$ lc include/thread.inc include/str.inc include/vec.inc nosuch.txt
     181 include/thread.inc
     157 include/str.inc
      94 include/vec.inc
lc: nosuch.txt: No such file or directory
     432 total; the longest is include/thread.inc
```

## Conditions
A mutex keeps threads out of each other's way; a **condition** lets a thread wait until another one has changed something: "the box has a number in it", "a place is free", "the gate is open". The state itself lives in ordinary variables protected by a mutex; the condition (a dword, 0 at the start) is only the place to sleep and to be woken:

```nasm
    ; the thread that waits
    mutex_lock mtx
    .while qword [ready] == 0           ; a loop, not an .if
        cond_wait cnd, mtx              ; sleeps without mtx, wakes with it
    .endw
    ; here ready != 0, and mtx is held
    mutex_unlock mtx

    ; the thread that changes the state
    mutex_lock mtx
    mov qword [ready], 1
    mutex_unlock mtx
    cond_signal cnd                     ; or cond_broadcast
```

Three rules make it work: the waiter checks the state **in a loop** (it can wake without reason, or find that another thread was quicker); the state is changed **only with the mutex held**; and the signal comes after the change. A signal when nobody waits is simply lost, which is harmless, because a thread that comes later checks the state before it waits. [[cond_signal]] wakes one waiter (one item, one free place), [[cond_broadcast]] all of them (finished, open, stop). The examples in [[cond_wait]] (a one-number mailbox between two threads), [[cond_signal]] (at most two threads at a time in one part of the code) and [[cond_broadcast]] (a start gate) are complete programs.

Under the hood a condition is a sequence number: a waiter reads it with the mutex held and asks the kernel to sleep only while it is unchanged (`futex` wait); a signal adds 1 and wakes (`futex` wake). A signal between the waiter's unlock and its sleep therefore cannot be missed.

## The work queue
An `NkQueue` is a list of items (nonzero qwords, usually pointers to a `struc` of work) that any number of threads push to and take from, and that knows when the work is **finished**: when it has been closed and every item pushed has been handled. It is built from a mutex and a condition, so a worker that finds it empty sleeps instead of spinning. Every worker runs the same loop:

```nasm
    queue_init q
    queue_push q, first_item            ; ... as many as there are
    queue_close q                       ; nothing more from outside
    cpu_count
    parallel_for rax, worker, 0, rax    ; one worker on each CPU

proc worker, index, ctx
    .next:
    queue_pop q                         ; waits while empty and work goes on
    jz .finished                        ; 0: all done, for every thread
    ; handle the item in rax; queue_push new items if it brings more work
    queue_done q
    jmp .next
    .finished:
endproc
```
`parallel_for N, worker, ctx, N` runs `worker` once on each of `N` threads, and returns when they have all seen the end; [[thread_start]] and [[thread_join]] work too, and so does a mix (producers that are threads of their own, as in [[queue_close]]).

The important property is that **work can feed itself**: a worker that handles one item may push new ones before its [[queue_done]], and the queue does not end while any item is being handled. Walking a directory tree (a folder brings its subfolders), searching a game tree, crawling links, all fit. The queue counts the items that are pushed and not yet done, plus one for "the outside" until [[queue_close]]; when that count reaches 0, every waiting [[queue_pop]] returns 0. [[dir_walk_parallel]] is built exactly like that.

**Queue or [[parallel_for]]?**

| | [[parallel_for]] | the work queue |
|---|---|---|
| the pieces | known in advance, numbered 0 to N-1 | arrive while the threads run, or are found by the work itself |
| cost per piece | one `lock xadd` | a mutex lock and unlock for the push, the pop and the done |
| order | any | first in, first out (taken in order, finished in any order) |
| typical use | a range of numbers, the items of a Vec | a producer and consumers, a tree, a graph, input read while others work |

When both would do, `parallel_for` is simpler. Whichever you use, give each piece enough work (some microseconds at least) for the bookkeeping not to matter.

The complete programs are in the macro notes: producer and consumers ([[queue_init]]), pointers to jobs ([[queue_push]]), a consumer that waits for items as they come ([[queue_pop]]), work that feeds itself, the 10 queens puzzle ([[queue_done]]), several producers ([[queue_close]]) and a queue in a local variable ([[queue_free]]).

## What threads share
Threads of one program share **everything** but their registers and their stacks:
- **Memory:** every global variable, every heap block, and also each other's stacks (a thread can read another's [[local]] variables if it has the address: see [[#Pitfalls]]).
- **Open files:** a descriptor opened in one thread works in all; closing it closes it for all. The file position is shared too: two threads reading the same descriptor get different pieces.
- **Signal handlers** (one set for the program; a signal sent to the process goes to any one thread that does not block it), the current directory, the user ids, the limits.
- **The end:** [[sys_exit]], [[quit]], [[die]], [[fail]] and a crash end the whole program, every thread at once.

Each thread has its own registers (including the flags, the direction flag and the `xmm` registers) and its own stack.

## What is safe in the library
Safe to use from several threads at once:
- **The heap:** [[mem_alloc]], [[mem_free]], [[mem_realloc]], [[mem_size]] (and so [[read_file]], [[vec_push]] on a vector of your own, [[map_set]] on a map of your own ...). The heap takes one lock on every call, but only once a second thread exists: until the first [[thread_start]] there is no locking at all, so single-threaded programs pay nothing. After it, the lock stays on for the rest of the program.
- [[vec_sort]] and [[vec_sort_unstable]] (on different vectors).
- **Printing:** [[print]], [[eprint]], [[fprint]], [[sprint]] and the number printers ([[print_udec]], [[print_sdec]], [[print_hex]]) build their text on the caller's stack. A `print` writes its text with one `write` call per 512 bytes, so lines shorter than that are never mixed with another thread's (the tests check 16000 lines from 8 threads). Several `print`s that make one line, though, can be split by another thread's line: build the line with one `print` (or [[sprint]], then one write).
- The `str` routines, [[hash.inc]], [[dir.inc]] (a [[dir_walk]] per thread; [[dir_walk_parallel]] runs its callback on several threads itself), [[file.inc]] (a reader per thread), [[net.inc]], [[time.inc]]: they keep their state on the stack or in memory you pass them.

Not safe without a lock of your own:
- **One Vec or Map used by two threads at once**, if either changes it. Reading only (nobody adds, removes or sorts) is fine. A `vec_push` may move the whole array, so an address from [[vec_at]] is only good while nobody else can push. Put a mutex next to it, as in [[mutex_unlock]]'s work queue.
- **[[random.inc]]:** one generator for the whole program, and [[rand]] is not atomic: two threads can get the same number or damage the state. Use it from one thread, take a lock around it, or give each thread its own small generator (a xorshift in a [[local]], seeded differently per thread).
- **C library functions inside a thread:** there is no libc thread setup (no thread-local storage, no `errno` of its own), so `printf`, `malloc` and the rest may crash or misbehave. Threads must run nasmkit code and system calls only, also in `main` programs. The main thread of a `main` program may of course call C as usual.
- **Terminal and screen state:** [[term_raw]], [[term_restore]], the screen-mode flags behind [[term_cleanup]], and ncurses belong to the whole process. Let one thread own the terminal.
- [[spawn.inc]]: its routines are not thread-safe; run other programs from one thread.

## Stacks and the guard page
Each thread gets one memory mapping (1 MiB of stack by default, the `STACK` argument of [[thread_start]] to change it):

| From the lowest address | Size | |
|---|---|---|
| guard page | 4 KiB | no access: touching it crashes |
| signal stack | 64 KiB | where the crash report runs |
| guard page | 4 KiB | right below the stack: running off the stack crashes here |
| stack | `STACK` | grows down from the top |
| handle | 48 bytes | function, argument, result, the mapping, the thread id |

A thread that recurses too deep or puts a huge buffer on its stack runs down off its stack and hits the guard page: an immediate `SIGSEGV` at the guilty instruction, instead of silently writing over other memory. Because each thread has its own signal stack, [[crash_report]] can still run and show where it happened; the tests check exactly that. The guard page lies directly below the stack, so the crash comes after `STACK` bytes (the test with a 64 KiB stack faults 64.9 KiB below the handle), and the signal stack below it is never overwritten.

[[thread_join]] gives the whole mapping back, which is why a handle must not be used after it.

## How thread_join knows a thread has ended
[[thread_start]] makes the thread with the `clone` system call and two flags that do the bookkeeping: `CLONE_PARENT_SETTID` makes the kernel write the new thread's id into the handle, and `CLONE_CHILD_CLEARTID` makes it write **0** there when the thread ends, and then wake anyone sleeping on that address with a *futex* ("fast user-space mutex": a system call that sleeps while a memory word holds a given value, and another one that wakes the sleepers). So [[thread_join]] is a loop: while the id is still there, `futex(&id, FUTEX_WAIT, id)`. When the kernel has cleared it, the thread is gone and its stack is no longer in use, so the mapping can be unmapped. (This is how the C library's `pthread_join` works too.)

## Memory order on x86-64
What one thread sees of another's memory writes, in plain words:
- **An aligned qword (or dword, word, byte) `mov` is atomic:** a reader gets the old value or the new one, never half of each. That is why a plain `mov rax, [counter]` reads a counter safely, and why flags and counters should be aligned (`resq` in `.bss` is).
- **A read-modify-write is not**, even in one instruction: `inc qword [x]` and `add [x], rax` read, change and write back, and another core can write in between. The `lock` prefix ([[LOCK]]) makes such an instruction indivisible: `lock xadd` ([[atomic_add]], [[atomic_inc]]), `lock cmpxchg` ([[atomic_cas]], the mutex). `xchg` with a memory operand is always locked ([[atomic_store]]).
- **Stores are seen in order:** if a thread writes A and then B, a thread that sees the new B also sees the new A. Loads are not reordered with each other either. So "write the data, then set a flag" works with plain `mov`s, as long as the reader reads the flag first and the data after.
- **The one reordering:** a load may be done before an *earlier* store of the same thread (to a different address) has become visible to the others, because stores wait in the core's store buffer. It only matters when two threads each write one variable and then read the other's. A locked instruction (or [[MFENCE]]) is a full barrier: everything before it is visible before anything after it. [[atomic_store]] is a store with that barrier.
- **Locks are barriers:** everything written before [[mutex_unlock]] is seen by the thread that takes the lock next, and everything a thread wrote is seen after [[thread_join]] returns. Code that only shares data under a mutex, or hands results back through `thread_join`, needs no further thought.

There is no compiler in between: in assembly every `mov` from memory really reads memory, so a loop `.while qword [stop] == 0` sees the change (C needs `volatile` or atomics for that).

## The mutex
A mutex is a dword with three states, after Ulrich Drepper's "Futexes Are Tricky":

| Value | Meaning |
|---|---|
| 0 | free |
| 1 | held, nobody waiting |
| 2 | held, and someone may be waiting |

[[mutex_lock]] first tries `lock cmpxchg` 0 → 1. When the lock is free (the usual case) that one instruction is all: **no system call**. Only if it is held does the thread set it to 2 and sleep with `futex(FUTEX_WAIT)` until it changes. [[mutex_unlock]] writes 0 with `xchg`; only if the old value was 2 does it make a system call to wake one sleeper. So an uncontended lock and unlock cost two atomic instructions (about 4 ns here), and threads that wait for a lock sleep instead of spinning.

It is not recursive, not fair (a thread that just released it can take it again before a woken one), and not checked (unlocking a mutex you do not hold is not detected).

## Pitfalls
- **Forgetting to join.** The results may not be there yet, and the thread's memory stays mapped. Join every thread you start.
- **Exiting while threads run.** [[sys_exit]] (and [[quit]], [[die]], [[fail]]) uses `exit_group`: every thread ends at once, in the middle of whatever it does, possibly in the middle of writing a file. Join the threads first.
- **A stack variable shared with a thread that outlives the function.** Passing the address of a [[local]] buffer to [[thread_start]] and returning before [[thread_join]] leaves the thread writing into a stack frame that is reused by the next call. Pass the address of `.bss` or heap memory, or join before returning. ([[parallel_for]] is safe here: it returns only when every call has finished.)
- **The register clobber rule still applies,** in every thread: macros clobber rax, rcx, rdx, rsi, rdi, r8–r11, and a thread function must keep rbx, rbp, r12–r15 (use [[uses]]), like every function called with the C convention ([[parallel_for]] keeps its own state in them while it calls yours). ([[nk_thread_start]] itself keeps the handle on the new thread's stack, so a thread function that wrongly changes `rbx` still has its result delivered.)
- **Recursive locking:** [[mutex_lock]] on a mutex the thread already holds deadlocks. So does taking two mutexes in different orders in different threads.
- **Naming a mutex `lock`:** a NASM instruction prefix; the program does not assemble.
- **False sharing.** Counters of different threads that lie in the same 64-byte cache line slow each other down badly, although no thread touches the other's counter: the cores pass the whole line back and forth. Keep per-thread data 64 bytes apart (`alignb 64`, or a 64-byte stride):

```nasm
; falseshare.asm - four counters side by side, or 64 bytes apart
%include "fmt.inc"
%include "thread.inc"
%include "time.inc"

%define TIMES 100000000

section .bss
alignb 64
counters: resb 4 * 64                   ; room for four cache lines
handles:  resq 4
gap:      resq 1                        ; bytes between the counters

section .text
global _start

; count(k): add 1 to counter k, TIMES times
proc count, k
    mov rdx, [k]
    imul rdx, [gap]
    lea rdx, [counters + rdx]
    mov ecx, TIMES
    .while rcx != 0
        inc qword [rdx]                 ; (only this thread writes it)
        dec rcx
    .endw
endproc

; run(gap): rax = milliseconds for four threads
proc run, g
    uses rbx, r12
    mov rax, [g]
    mov [gap], rax
    time_mono
    mov r12, rax
    xor ebx, ebx
    .while rbx < 4
        thread_start count, rbx
        mov [handles + rbx*8], rax
        inc rbx
    .endw
    xor ebx, ebx
    .while rbx < 4
        thread_join qword [handles + rbx*8]
        inc rbx
    .endw
    time_mono
    sub rax, r12
    xor edx, edx
    mov ecx, 1000000
    div rcx
endproc

_start:
    invoke run, 8
    mov rbx, rax
    invoke run, 64
    print "counters 8 bytes apart: %d ms; 64 bytes apart: %d ms\n", rbx, rax
    sys_exit 0
```
```text
counters 8 bytes apart: 1607 ms; 64 bytes apart: 26 ms
```
The same work, about 50 to 90 times slower when the four counters share a cache line (Ryzen 5 5600X; the numbers vary from run to run).
- **More threads than CPUs** make computing slower, not faster; [[cpu_count]] says how many can run.
- **Debugging:** gdb follows threads (`info threads`, `thread N`, `thread apply all bt`); see [[Debugging with edb and gdb]]. A crash in any thread is reported by [[crash_report]] with that thread's registers and line.

## See also
- [[Recipe - Use All CPU Cores]]
- [[heap.inc]], [[vec.inc]], [[time.inc]]
- [[LOCK]], [[XADD]], [[CMPXCHG]], [[XCHG]], [[MFENCE]], [[PAUSE]]
- [[dir_walk_parallel]]: a directory tree read on all cores, with the work queue
- [[sys_exit_thread]], [[libnasmkit Routines#lib/thread.asm]], [[libnasmkit Routines#lib/mutex.asm]], [[libnasmkit Routines#lib/queue.asm]]
