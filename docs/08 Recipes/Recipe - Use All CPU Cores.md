---
tags: [recipe, layer/thread]
---
# Recipe - Use All CPU Cores

**Goal:** make a program that computes a lot run several times faster by spreading the work over every CPU of the machine, with [[parallel_for]] from [[thread.inc]].

The pattern is always the same:
1. Cut the work into **pieces** that do not depend on each other: ranges of numbers, items of a list, files.
2. Write a function `piece(i, ctx)` that does piece `i` and puts its result where nobody else writes: a slot of its own (`results[i]`), or one [[atomic_add]] into a shared total.
3. `parallel_for PIECES, piece, ctx`: one thread per CPU takes pieces until none is left. When it returns, every piece is done and every result is in memory.
4. Put the results together in the main thread.

All the numbers below were measured on an AMD Ryzen 5 5600X (6 cores, 12 hardware threads) under Debian; [[cpu_count]] says 12 there.

## Method 1: a range of numbers
`primes` counts the primes below 5 million by trial division (slow on purpose: a stand-in for any computation). The range is cut into 500 pieces of 10000 numbers. Each piece counts its primes in a register and adds the count to `found` once. It runs the count once with 1 thread and once with one per CPU, and compares:

```nasm
; primes.asm - count the primes below 5 million, on one CPU and then on all
%include "fmt.inc"
%include "thread.inc"
%include "time.inc"

%define LIMIT 5000000
%define CHUNK 10000                     ; numbers per piece of work

section .bss
found: resq 1                           ; primes counted so far (all threads)

section .text
global _start

; is_prime(n): rax = 1 or 0, by trial division with odd divisors
proc is_prime, n
    mov r8, [n]
    .if r8 < 2
        return 0
    .endif
    .if r8 < 4
        return 1                        ; 2 and 3
    .endif
    test r8b, 1
    .if zero
        return 0                        ; even
    .endif
    mov ecx, 3
    .while 1
        mov rax, rcx
        mul rcx                         ; rax = d * d
        .break rax > r8                 ; no divisor up to the square root
        mov rax, r8
        xor edx, edx
        div rcx
        .if rdx == 0
            return 0
        .endif
        add rcx, 2
    .endw
    return 1
endproc

; count_piece(i, ctx): the primes in [i*CHUNK, (i+1)*CHUNK), added to found
proc count_piece, i, ctx
    uses rbx, r12, r13
    imul rbx, [i], CHUNK                ; this number
    lea r12, [rbx + CHUNK]              ; the end of the piece
    xor r13d, r13d                      ; primes in it
    .while rbx < r12
        invoke is_prime, rbx
        add r13, rax
        inc rbx
    .endw
    atomic_add found, r13               ; one locked add per piece
endproc

; timed(threads): rax = milliseconds to count them all with that many threads
proc timed, threads
    uses rbx, r12, r13
    mov qword [found], 0
    time_mono
    mov rbx, rax
    parallel_for LIMIT / CHUNK, count_piece, 0, qword [threads]
    mov r12, rax                        ; threads used
    time_mono
    sub rax, rbx
    xor edx, edx
    mov ecx, 1000000
    div rcx                             ; ns -> ms
    mov r13, rax
    print "%2d thread(s): %d primes below %d in %d ms\n", r12, qword [found], LIMIT, r13
    mov rax, r13
endproc

_start:
    invoke timed, 1
    mov r12, rax                        ; ms with one thread
    invoke timed, 0                     ; 0: one thread per CPU
    mov r13, rax
    imul rax, r12, 10
    xor edx, edx
    div r13                             ; ten times the speed-up
    xor edx, edx
    mov ecx, 10
    div rcx
    print "speed-up: %d.%d times\n", rax, rdx
    .if r13 < r12
        print "faster: yes\n"
    .else
        print "faster: no (one CPU only?)\n"
    .endif
    sys_exit 0
```
```text
 1 thread(s): 348513 primes below 5000000 in 551 ms
12 thread(s): 348513 primes below 5000000 in 89 ms
speed-up: 6.1 times
faster: yes
```
The count is the same both times; the times, and so the speed-up, vary a little from run to run (5.9 to 6.1 times here). With one CPU (`taskset -c 0 ./primes`) both runs use 1 thread and it says `faster: no`.

### How the speed grows with the threads
The same program with `THREADS` = 1, 2, 3, ...:

| Threads | 1 | 2 | 3 | 4 | 6 | 8 | 12 | 24 |
|---|---|---|---|---|---|---|---|---|
| ms | 515 | 259 | 173 | 130 | 104 | 103 | 86 | 86 |
| speed-up | 1.0 | 2.0 | 3.0 | 4.0 | 5.0 | 5.0 | 6.0 | 6.0 |

- Up to 4 threads the speed grows with the threads, exactly: the pieces need no communication.
- 6 threads on 6 cores give 5 times, not 6: with every core busy, the CPU lowers its clock (boost) a little.
- 12 threads use the second hardware thread of each core (SMT, "hyper-threading"). The two share the core's arithmetic units, so they add about 20 % here, not 100 %. How much SMT gives depends on the work: code that waits for memory gains more, code that keeps one unit busy (this `div` loop) less.
- 24 threads on 12 hardware threads gain nothing and lose nothing: they take turns. That is why [[parallel_for]] uses [[cpu_count]] threads by default.

### Choosing the piece size
The same program with other piece sizes (12 threads):

| `CHUNK` | Pieces | ms | |
|---|---|---|---|
| 1 | 5000000 | 115 | one `lock xadd` to take every number, and one `atomic_add` to `found` per number: the 12 threads fight over two cache lines |
| 100 | 50000 | 85 | |
| 10000 | 500 | 86 | |
| 1000000 | 5 | 141 | only 5 threads have work, and the last piece (the biggest numbers) takes longest while the others wait |

Anywhere between "a few microseconds of work per piece" and "a few times more pieces than threads" is fine. Uneven pieces (here the numbers near 5 million cost more than those near 0) balance themselves as long as there are many: a thread that finishes early simply takes the next.

## Method 2: a list of items
Often the pieces are things in a list: files, lines, records. Collect them into a [[vec.inc|Vec]] first, in one thread, then let `parallel_for` go over the indexes. Reading the Vec from many threads is safe as long as nobody adds to it.

`hashtree DIR` collects every regular file of a tree with [[dir_walk]], then hashes them all with [[xxh64_file]] (which reads 64 KiB at a time: memory is no limit), once with 1 thread and once with all. Each call writes the hash into its own `Item`. At the end the hashes are XORed into one fingerprint of the tree, which does not depend on the order (Python's `xxhash` gives the same fingerprint for `/usr/include`):

```nasm
; hashtree.asm - hash every file of a directory tree, on one CPU and on all
;   hashtree DIR
%include "fmt.inc"
%include "args.inc"
%include "dir.inc"
%include "heap.inc"
%include "vec.inc"
%include "hash.inc"
%include "time.inc"
%include "thread.inc"

struc Item                              ; one file
    .path: resq 1                       ; a copy of its path (heap)
    .hash: resq 1                       ; XXH64 of its contents
    .err:  resq 1                       ; 0, or -errno from xxh64_file
endstruc

section .bss
files: resb Vec_size                    ; Items
bytes: resq 1                           ; all their sizes added up

section .text
global _start

; collect(path, type, depth, ctx): keep the regular files (one thread: no lock)
proc collect, path, type, depth, ctx
    uses rbx, r12
    .if qword [type] == DT_REG
        file_size qword [path]
        .if rax >= 0
            add [bytes], rax
        .endif
        strlen qword [path]
        lea rbx, [rax + 1]
        mem_alloc rbx
        mov r12, rax
        mem_copy r12, qword [path], rbx ; the path is only valid during the call
        vec_add files                   ; rax = the new, zeroed Item
        mov [rax + Item.path], r12
    .endif
    return WALK_CONTINUE
endproc

; hash_one(i, ctx): hash file i. Nobody adds to the Vec now, so reading it
; from several threads is safe; each call writes only its own Item.
proc hash_one, i, ctx
    uses rbx
    vec_at files, qword [i]
    mov rbx, rax
    xxh64_file qword [rbx + Item.path], -1
    mov [rbx + Item.err], rax
    mov [rbx + Item.hash], rdx
endproc

; pass(threads): hash them all; rax = milliseconds
proc pass, threads
    uses rbx
    time_mono
    mov rbx, rax
    parallel_for qword [files + Vec.len], hash_one, 0, qword [threads]
    time_mono
    sub rax, rbx
    xor edx, edx
    mov ecx, 1000000
    div rcx
endproc

_start:
    args_init
    arg 1
    .if rax == 0
        fail "usage: hashtree DIR"
    .endif
    mov rbx, rax
    vec_init files, Item_size
    dir_walk rbx, collect, 0
    shr qword [bytes], 20
    print "%d files, %d MiB\n", qword [files + Vec.len], qword [bytes]
    invoke pass, 0                      ; once to get the files into the cache
    invoke pass, 1
    mov r12, rax
    invoke pass, 0
    mov r13, rax
    cpu_count
    print "1 thread: %d ms, %d threads: %d ms\n", r12, rax, r13
    ; a fingerprint of the whole tree: the hashes XORed (order does not matter)
    xor r14d, r14d                      ; fingerprint
    xor r15d, r15d                      ; files that could not be read
    xor ebx, ebx
    .while rbx < qword [files + Vec.len]
        vec_at files, rbx
        xor r14, [rax + Item.hash]
        .if qword [rax + Item.err] != 0
            inc r15
        .endif
        inc rbx
    .endw
    print "fingerprint %016x, %d unreadable\n", r14, r15
    sys_exit 0
```
```text
$ hashtree /usr/include
8207 files, 106 MiB
1 thread: 48 ms, 12 threads: 6 ms
fingerprint 3b49575700636677, 0 unreadable
$ hashtree /usr/lib/python3
44662 files, 727 MiB
1 thread: 251 ms, 12 threads: 37 ms
fingerprint eecb44e4fab8cb1e, 0 unreadable
```
About 7 to 8 times faster. Both timed passes read files that are already in the page cache (the first, untimed pass put them there): this measures hashing and system calls, not the disk. From a cold disk the disk sets the pace, but several threads still help, an SSD in particular, since it serves several reads at once.

## Things to keep in mind
- **Measure.** Not everything gets faster: work that waits for one disk, or that is mostly one shared data structure, may not. [[time_mono]] around the `parallel_for`, with `THREADS` = 1 and 0, as above, tells you.
- **Results to private places.** `results[i]` or one `Item` per piece needs no lock. A shared total needs [[atomic_add]], once per piece. A shared structure (a [[map.inc|Map]] of words, a Vec everyone appends to) needs a [[mutex_lock]]; better still, give each piece its own and merge them at the end.
- **Per-thread data 64 bytes apart.** Counters or sums of different threads in the same cache line slow each other down badly: see false sharing in [[thread.inc#Pitfalls]].
- **No C library calls in the pieces,** and no [[rand]] (one generator for the program). See [[thread.inc#What is safe in the library]].
- **Print after `parallel_for`,** from the main thread, so the output is in a fixed order. A `print` from inside a piece works (lines are not mixed) but comes out in whatever order the threads run.

## See also
- [[parallel_for]], [[thread_start]], [[atomic_add]], [[cpu_count]]
- [[thread.inc]], [[time.inc]], [[Recipe - Walk a Directory Tree]], [[hash.inc]]
