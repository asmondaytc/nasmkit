---
tags: [layer]
---
# dir.inc

Directories and paths: read a directory entry by entry, walk a whole tree with a callback (in one thread, or on every CPU; before and after each directory's contents), delete a tree like `rm -r`, take paths apart and put them together, ask what is at a path, and match file names against shell patterns (`*.asm`). System calls only, no libc.

```nasm
%include "dir.inc"
    dir_walk "src", visit, my_data      ; visit(path, type, depth, context)
    dir_walk_parallel "src", visit, my_data ; the same on all CPUs (visit thread-safe)
    dir_walk "src", visit, my_data, WALK_POST ; also after each directory's contents
    remove_tree "build"                 ; rm -r, links never followed
    glob_match "*.asm", rax             ; rax = 1 / 0
```

## When to use it
Programs that work on files they did not get one by one on the command line: search a tree (like `find`), add up sizes (`du`), process every source file of a project, clean out a build directory, look for a configuration file in a few places. [[Application - ff]] is the model program.

## What it includes and needs
- Includes [[str.inc]], [[io.inc]] and [[proc.inc]], so [[str_eq]], [[str_copy]], [[or_die]], [[proc]] and `.if` come with it.
- Runtime: `lib/dir.asm` (and `lib/pwalk.asm` for [[dir_walk_parallel]], which uses [[thread.inc]]'s threads and work queue) in `libnasmkit.a`, linked automatically. System calls only. Handles of [[dir_open]] come from the kit's heap ([[heap.inc]]).
- Constants: `DT_*` entry types, `WALK_*` callback results, `WALK_POST` (walk flag), `REMOVE_XDEV` ([[remove_tree]] flag), `PATH_MAX` (4096), `NK_WALK_MAX_DEPTH` (512), `O_NOFOLLOW`; see [[File and IO Constants#Directory entry types]].
- `struc NkWalkEntry`: what a walk callback's 5th argument points to (`.path`, `.name`, `.dirfd`, `.depth`, `.type`, `.parent`, `.data`, `.after`); see [[dir_walk#The walk entry]].

## Macros
| Macro | Does | `rax` (and `rdx`) |
|---|---|---|
| [[dir_open]] `PATH` | open a directory | handle or `-errno` |
| [[dir_open_at]] `DIRFD, NAME` | the same, relative to an open directory | handle or `-errno` |
| [[dir_next]] `H` | next entry (`.` and `..` skipped) | name, 0 at the end; `rdx` = type |
| [[dir_close]] `H` | close, free the handle | 0 or `-errno` |
| [[dir_walk]] `PATH, CALLBACK, CONTEXT [, FLAGS]` | call `CALLBACK(path, type, depth, context, entry)` for a whole tree (`WALK_POST`: also after each directory's contents) | 0 or 1 (stopped); `rdx` = errors |
| [[dir_walk_parallel]] `PATH, CALLBACK, CONTEXT [, THREADS [, FLAGS]]` | the same, directories read by several threads at once | 0 or 1 (stopped); `rdx` = errors |
| [[remove_tree]] `PATH [, FLAGS]` | delete a tree like `rm -r` (`REMOVE_XDEV`: stay on one file system) | 0 or `-errno` (first failure); `rdx` = not removed |
| [[path_join]] `DST, A, B, SIZE` | `A/B` with one slash | length (≥ `SIZE`: cut) |
| [[path_base]] `S` | last part: `c` of `a/b/c` | pointer into `S` |
| [[path_dir]] `DST, S, SIZE` | all but the last part: `a/b` | length |
| [[path_ext]] `S` | extension: `.gz` of `x.tar.gz` | pointer into `S` (`""` if none) |
| [[file_type]] `PATH` | what is there (links not followed) | `DT_*` or `-errno` |
| [[file_size]] `PATH` | size in bytes | size or `-errno` |
| [[is_dir]] `PATH` | directory (or a link to one)? | 1 / 0 |
| [[glob_match]] `PATTERN, S` | shell pattern `* ? [a-z] [!x] \x` | 1 / 0 |

## A complete program
`dirsum` adds up a tree: how many files, directories and links, how many bytes, and which file is the biggest. The callback gets everything through its context pointer, a `struc` in `.bss`, so it needs no other globals:

```nasm
; dirsum.asm - sum up a directory tree: files, bytes, the biggest file
;   dirsum [DIR]
%include "dir.inc"
%include "fmt.inc"
%include "args.inc"

struc Sum                               ; the walk's context
  .files:   resq 1
  .dirs:    resq 1
  .links:   resq 1
  .bytes:   resq 1
  .errors:  resq 1
  .biggest: resq 1                      ; its size ...
  .name:    resb PATH_MAX               ; ... and its path
endstruc

section .bss
sum: resb Sum_size

section .text
global _start

proc add_up, path, type, depth, ctx
    uses rbx, r12
    mov rbx, [ctx]
    mov rax, [type]
    .if rax < 0                         ; could not read a directory
        eprint "dirsum: %s: ", qword [path]
        mov rax, [type]
        eprint_errno
        eprint "\n"
    .elseif rax == DT_DIR
        inc qword [rbx + Sum.dirs]
    .elseif rax == DT_LNK
        inc qword [rbx + Sum.links]     ; counted, never followed
    .elseif rax == DT_REG
        inc qword [rbx + Sum.files]
        file_size qword [path]
        .if rax >= 0
            mov r12, rax
            add [rbx + Sum.bytes], r12
            .if r12 > [rbx + Sum.biggest]
                mov [rbx + Sum.biggest], r12
                lea rdi, [rbx + Sum.name]
                str_copy rdi, qword [path], PATH_MAX
            .endif
        .endif
    .endif
    return WALK_CONTINUE
endproc

_start:
    args_init
    arg 1
    .if rax == 0
        lea rax, [dot]
    .endif
    dir_walk rax, add_up, sum
    mov [sum + Sum.errors], rdx
    print "%d files, %d directories, %d links, %d bytes\n", qword [sum + Sum.files], \
          qword [sum + Sum.dirs], qword [sum + Sum.links], qword [sum + Sum.bytes]
    print "biggest: %s (%d bytes)\n", sum + Sum.name, qword [sum + Sum.biggest]
    .if qword [sum + Sum.errors] != 0
        quit 1
    .endif
    quit 0

section .rodata
dot: db ".", 0
```
```text
20 files, 1 directories, 0 links, 110218 bytes
biggest: include/syscalls.inc (23814 bytes)
```

Run on the kit's `include` directory (`dirsum include`). For a path that does not exist the callback gets `-ENOENT` and the program says so:

```text
dirsum: /nonexistent: No such file or directory
0 files, 0 directories, 0 links, 0 bytes
biggest:  (0 bytes)
```

## Walking on several threads
[[dir_walk_parallel]] takes the same arguments and the same callback as [[dir_walk]], reports the same paths, types, depths and errors, and returns the same result, but reads several directories at once, one thread per CPU unless `THREADS` says otherwise. On a big tree, and with a callback that does system calls of its own (a `stat` per file), it is faster: [[Application - dupes|dupes]] on 40,000 small files takes 66 ms instead of about 100 on 12 threads.

The price is that the callback runs **on several threads at the same time**:
- Whatever it changes that is shared must be updated atomically ([[atomic_inc]], [[atomic_add]]) or under a [[mutex_lock]]. `dirsum` above would make its counters atomic and put the biggest-file check (a size and a path that belong together) under a mutex; [[dir_walk_parallel]]'s example `pdu` is exactly that program.
- No shared scratch buffers: a `struct stat` for [[sys_fstatat]] goes into a [[local]] variable, not `.bss`.
- **Printing:** a [[print]] writes in pieces of 512 bytes, so a line with a long path can be cut by another thread's line. Lock a mutex around printing in the callback when paths can be long.
- The order is not depth first and changes from run to run (a directory still comes before what is in it, so `WALK_SKIP` works). Sort if you need an order.

`dir_walk` stays the right choice for small trees, for a callback that must see a fixed order, for a slow spinning disk, and where a tree may be changed by others while a program deletes in it (see the notes of [[dir_walk_parallel]]).

## Building a tree, totals, deleting
The callback's 5th argument, the walk entry ([[dir_walk#The walk entry]]), gives what a program that builds something from a tree needs without parsing paths: the entry's **name** and the **directory descriptor** the walk has open (`fstatat(dirfd, name, ...)` instead of a second lookup of the whole path), and a value per directory: what a directory's call stores in `.data` comes back as `.parent` in the calls of everything inside it. A program that builds a tree in memory stores each directory's node there and finds every entry's parent node at once ([[Application - nkdu|nkdu]]); with [[dir_walk_parallel]] that is safe without a lock, because the value is stored before the directory is handed to another thread.

With the flag `WALK_POST` each directory gets one more call when everything in it is done (`.after` = 1): the place to add up totals from the bottom (the `dutree` and `pdutree` examples of [[dir_walk]] and [[dir_walk_parallel]]) or to remove a directory once it is empty. [[remove_tree]] is exactly that: `rm -r` that never follows a link, removes everything relative to the directory it is in, goes on after a failure and reports the first reason and the count.

## Pitfalls
- **Names and paths are borrowed.** The name from [[dir_next]] lives until the next `dir_next`; the path (and the walk entry) given to a [[dir_walk]] or [[dir_walk_parallel]] callback lives until the callback returns. Copy what you keep ([[str_copy]] into your own buffer, as `dirsum` does for the biggest file).
- **`rdx` is part of some results** ([[dir_next]]'s type, [[dir_walk]]'s error count) and the next macro or print overwrites it. Move it to rbx or r12–r15 straight away.
- **Errors are negative.** [[dir_open]], [[file_type]] and [[file_size]] return `-errno`; test with [[jerr]], `or_die` or `.if rax < 0` before using the value.
- **The callback is a function**: it must keep rbx, rbp and r12–r15 (`uses` in a [[proc]]) and return a `WALK_*` value in `rax`. Forgetting the `return` leaves whatever the last macro put in `rax`, which may be `WALK_STOP` (2) by accident.
- **Symbolic links:** [[dir_next]], [[dir_walk]] and [[file_type]] report a link as `DT_LNK`; [[is_dir]], [[file_size]] and [[dir_open]] look through it.
- **Order:** entries come in the file system's order, not sorted.

## See also
- [[Recipe - Walk a Directory Tree]], [[Application - ff]], [[Recipe - Use All CPU Cores#Walking a tree on all cores]]
- [[file.inc]] (reading the files you found), [[str.inc]]
- [[sys_getdents64]], [[sys_fstatat]], [[sys_openat]]: the system calls underneath
- [[libnasmkit Routines#lib/dir.asm]]
