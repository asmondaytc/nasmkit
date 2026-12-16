---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# dir_walk_parallel

Walk a whole directory tree like [[dir_walk]], with the same callback, the same reports and the same result, but read the directories on several threads at once (one per CPU unless you say otherwise). Faster on big trees; the callback must be thread-safe.

## Syntax
```nasm
dir_walk_parallel PATH, CALLBACK, CONTEXT
dir_walk_parallel PATH, CALLBACK, CONTEXT, THREADS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | where to start: a directory (or any path) | label, register, `qword [mem]`, `"literal"` |
| `CALLBACK` | address of your function (a [[proc]] works) | label, register |
| `CONTEXT` | any 64-bit value, passed to every call: usually the address of your own data | label, register, immediate, `qword [mem]` |
| `THREADS` | how many threads read directories; 0 or left out = [[cpu_count]] (at most 64) | immediate, register, `qword [mem]` |

The callback is the one of [[dir_walk]]: `CALLBACK(path, type, depth, context)` with the C calling convention, returning `WALK_CONTINUE`, `WALK_SKIP` or `WALK_STOP`; `type` is a `DT_*` constant or, for an error, `-errno` with the path of the directory concerned. The errors are the same: `-EACCES`, `-ENOENT`, `-ENAMETOOLONG`, `-ELOOP` (more than `NK_WALK_MAX_DEPTH` levels), and `-ENOMEM` if a directory could not be queued. **It is called from several threads at the same time.**

## Result
- `rax` = 0 when everything was walked, 1 if a callback returned `WALK_STOP`.
- `rdx` = the number of errors reported to the callback.
- Every path is reported exactly once, as by [[dir_walk]]; only the order differs. When the macro returns, all threads are finished.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
`pdu` adds up a tree like `du`: files, directories, bytes, and the biggest file. The counters are single qwords, so [[atomic_inc]] and [[atomic_add]] are enough; the biggest file is a size *and* a path that must change together, so that takes a mutex. An error message is printed under the same mutex (see the notes).

```nasm
; pdu.asm - add up the sizes in a directory tree, reading it on every CPU
;   pdu [DIR [THREADS]]
%include "dir.inc"
%include "fmt.inc"
%include "args.inc"
%include "thread.inc"

struc Sum                               ; the walk's context, shared by all threads
  .files:   resq 1                      ; counters: atomic_add / atomic_inc
  .dirs:    resq 1
  .bytes:   resq 1
  .biggest: resq 1                      ; the biggest file: its size and its
  .name:    resb PATH_MAX               ; path, changed together under .lock
  .lock:    resd 1                      ; (also held while printing an error)
endstruc

section .bss
sum: resb Sum_size

section .text
global _start

; add_up(path, type, depth, ctx): runs on several threads at once
proc add_up, path, type, depth, ctx
    uses rbx, r12
    mov rbx, [ctx]
    mov rax, [type]
    .if rax < 0                         ; a directory that could not be read
        lea r12, [rbx + Sum.lock]
        mutex_lock r12                  ; a long path is written in pieces:
        eprint "pdu: %s: ", qword [path] ; keep the line in one piece
        mov rax, [type]
        eprint_errno
        eprint "\n"
        mutex_unlock r12
    .elseif rax == DT_DIR
        lea rax, [rbx + Sum.dirs]
        atomic_inc rax
    .elseif rax == DT_REG
        lea rax, [rbx + Sum.files]
        atomic_inc rax
        file_size qword [path]          ; its own stat buffer: thread-safe
        .if rax >= 0
            mov r12, rax
            lea rax, [rbx + Sum.bytes]
            atomic_add rax, r12
            .if r12 > [rbx + Sum.biggest]   ; a quick look without the lock,
                lea rax, [rbx + Sum.lock]
                mutex_lock rax
                .if r12 > [rbx + Sum.biggest] ; and again with it
                    mov [rbx + Sum.biggest], r12
                    lea rdi, [rbx + Sum.name]
                    str_copy rdi, qword [path], PATH_MAX
                .endif
                lea rax, [rbx + Sum.lock]
                mutex_unlock rax
            .endif
        .endif
    .endif
    return WALK_CONTINUE
endproc

_start:
    args_init
    xor r13d, r13d                      ; threads: 0 = one per CPU
    arg 2
    .if rax != 0
        parse_udec rax
        mov r13, rax
    .endif
    arg 1
    .if rax == 0
        lea rax, [dot]
    .endif
    dir_walk_parallel rax, add_up, sum, r13
    mov rbx, rdx                        ; errors
    mov rax, [sum + Sum.bytes]
    shr rax, 20
    print "%d files, %d directories, %d bytes (%d MiB)\n", qword [sum + Sum.files], \
          qword [sum + Sum.dirs], qword [sum + Sum.bytes], rax
    print "biggest: %s (%d bytes)\n", sum + Sum.name, qword [sum + Sum.biggest]
    .if rbx != 0
        quit 1
    .endif
    quit 0

section .rodata
dot: db ".", 0
```
```text
$ pdu /usr/include
8207 files, 462 directories, 111366330 bytes (106 MiB)
biggest: /usr/include/llvm-21/llvm/Testing/Demangle/DemangleTestCases.inc (5246251 bytes)
$ pdu /usr/include 1
8207 files, 462 directories, 111366330 bytes (106 MiB)
biggest: /usr/include/llvm-21/llvm/Testing/Demangle/DemangleTestCases.inc (5246251 bytes)
$ pdu /root
pdu: /root: Permission denied
0 files, 1 directories, 0 bytes (0 MiB)
biggest:  (0 bytes)
```

The counts are those of `find /usr/include -type f` and `-type d`, and the bytes the sum of their `%s`. With `THREADS` = 1 the result is the same.

## Notes
- **The callback runs on several threads at once.** Everything it changes that another call could change too must be an atomic update ([[atomic_add]], [[atomic_inc]]) or under a [[mutex_lock]]. Its own [[local]] variables and the system calls it makes are private; a shared static buffer (one `struct stat` in `.bss` for every call) is not: use a [[local]] (as `dupes` does) or a routine with its own buffer ([[file_size]]). See [[thread.inc#What is safe in the library]].
- **Lock around printing when paths can be long.** A [[print]] writes its text with one `write` per 512 bytes, so a line longer than that (a deep path) can be cut by another thread's line. Short lines are never mixed. If a callback prints paths, take a mutex around the [[print]] (and around a line made of several prints), as `pdu` does for its error lines.
- **The order is not fixed.** A directory is still reported before what is in it, so `WALK_SKIP` works as with [[dir_walk]], but the walk is not depth first: the threads take whole directories from a queue in the order they were found, so different subtrees are reported mixed, and the order changes from run to run (even with `THREADS` = 1 it is breadth first, not depth first). Collect and sort if you need an order; use [[dir_walk]] if you need depth first.
- **`WALK_STOP` stops all threads soon**, not at once: calls already running on other threads finish, and a few more entries can still be reported. `rax` = 1 then.
- **The path is valid only during the call**, as with [[dir_walk]]; each thread has its own path buffer. Copy what you keep.
- The start `PATH` is reported first, at depth 0, by the calling thread, before any other thread is started.
- **When it pays off:** trees with many directories, and callbacks that do system calls of their own (a `stat` per file). With it, [[Application - dupes|dupes]] on 40,000 small files went from about 100 to 66 ms on 12 threads (Ryzen 5 5600X). A tree of one directory gains nothing: a directory is read by one thread. From a spinning hard disk, reading in many places at once can be slower than one thread.
- **Resources:** each thread has a `PATH_MAX` path buffer on its stack and one 32 KiB read buffer; each directory waiting to be read is a small heap block (its path). Only one descriptor per thread is open at a time, so there is no limit from open files (unlike [[dir_walk]], which keeps one per level open).
- **Symbolic links** are reported, never followed, as by [[dir_walk]]. One difference: each directory is opened by its full path (with `O_NOFOLLOW`, so the directory itself cannot be a link), not relative to its parent's descriptor. If someone replaces a directory *higher up* with a link while the walk runs, the rest of that subtree is read through the link. For a program that deletes files in trees that other users can change, [[dir_walk]] is the careful choice.
- The callback is called with `rsp` 16-byte aligned. Its threads are ordinary nasmkit threads: no C library calls in the callback (see [[thread.inc]]).

## Under the hood
```nasm
    ; rdi = PATH, rsi = CALLBACK, rdx = CONTEXT, rcx = THREADS
    call nk_dir_walk_parallel           ; lib/pwalk.asm
```
[[nk_dir_walk_parallel]] is built from the kit's own parts. It `fstatat`s the start (`AT_SYMLINK_NOFOLLOW`) and reports it. If it is a directory, it puts it as the first item into an `NkQueue` on its stack ([[queue_init]], [[queue_push]], [[queue_close]]) and calls [[parallel_for]] with one call per thread. Each call is a worker loop: [[queue_pop]] a directory (a heap block: depth, path length, path), open it, read it with [[dir_next]]'s routine, report every entry, [[queue_push]] each subdirectory the callback did not skip, close it, free the item, [[queue_done]]. The queue is finished when no directory waits and none is being read, and then every worker's `queue_pop` returns 0. Errors are counted with `lock inc`; `WALK_STOP` sets a flag that every worker checks before each entry, and the remaining items are then just taken and freed.

## See also
- [[dir_walk]]: one thread, depth first
- [[queue_pop]], [[parallel_for]], [[mutex_lock]], [[atomic_add]]
- [[Recipe - Use All CPU Cores#Walking a tree on all cores]], [[Application - dupes]]
- [[dir.inc]]
