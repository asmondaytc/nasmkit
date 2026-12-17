---
tags: [recipe, layer/dir]
---
# Recipe - Walk a Directory Tree

**Goal:** work on the files in a directory, or in a whole tree of directories: list them, pick some by name, add up sizes, read each one.

[[dir.inc]] has two ways to do it:

| | One directory: [[dir_open]] + [[dir_next]] + [[dir_close]] | A whole tree: [[dir_walk]] |
|---|---|---|
| You get | names (`a.txt`) and types | full paths (`src/lib/a.txt`), types and depths |
| Control | your own loop | a callback that returns `WALK_CONTINUE`, `WALK_SKIP` or `WALK_STOP` |
| Subdirectories | not entered (open them yourself, [[dir_open_at]]) | entered, depth first; links never followed |
| Errors | `-errno` from `dir_open` / `dir_next` | reported to the callback with type = `-errno`; the walk goes on |

## Method 1: one directory

`lsdir` lists a directory, with `/` after directories and `@` after symbolic links:

```nasm
; lsdir.asm - list one directory: '/' after directories, '@' after links
;   lsdir [DIR]
%include "dir.inc"
%include "fmt.inc"
%include "args.inc"

section .text
global _start
_start:
    args_init
    arg 1
    .if rax == 0
        lea rax, [dot]
    .endif
    mov r12, rax
    dir_open r12
    or_die "lsdir"
    mov rbx, rax                        ; the handle
.next:
    dir_next rbx
    test rax, rax
    jz .end                             ; 0: the end
    or_die "lsdir: reading"             ; < 0: a read error
    mov r13, rdx                        ; the type: keep it across print
    print_cstr rax                      ; the name: valid until the next dir_next
    .if r13 == DT_DIR
        print_lit "/"
    .elseif r13 == DT_LNK
        print_lit "@"
    .endif
    print_nl
    jmp .next
.end:
    dir_close rbx
    quit 0

section .rodata
dot: db ".", 0
```
```text
build/
nkproject
src/
include/
```

The loop is always the same: [[dir_next]] until it returns 0, `or_die` (or your own check) for a negative value, the name in `rax`, the type in `rdx`. Copy `rdx` into a register the next macro will not clobber before you print anything (here `r13`).

To look at an entry more closely (its size, its time), stat it by name through the directory's descriptor instead of building a path: `sys_fstatat qword [rbx + NkDir.fd], rax, st, AT_SYMLINK_NOFOLLOW` (the [[dir_next]] example does this).

## Method 2: the whole tree

`countlines` counts the lines of every file under a directory whose name matches a pattern (`*.asm` by default), leaving out `build` and `.git` directories. The options and totals travel in a `struc` passed as the walk's context:

```nasm
; countlines.asm - count the lines of the files that match a pattern, in a
; whole tree (build and .git directories left out)
;   countlines DIR [PATTERN]          (PATTERN defaults to *.asm)
%include "dir.inc"
%include "file.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

struc Job                               ; the walk's context
  .pattern: resq 1
  .files:   resq 1
  .lines:   resq 1
endstruc

section .bss
job: resb Job_size

section .text
global _start

proc visit, path, type, depth, ctx
    uses rbx, r12, r13
    mov rbx, [ctx]
    .if qword [type] < 0
        eprint "countlines: cannot read %s\n", qword [path]
        return WALK_CONTINUE
    .endif
    path_base qword [path]
    mov r12, rax                        ; the name
    .if qword [type] == DT_DIR
        str_eq r12, "build"
        .if rax
            return WALK_SKIP
        .endif
        str_eq r12, ".git"
        .if rax
            return WALK_SKIP
        .endif
        return WALK_CONTINUE
    .endif
    .if qword [type] != DT_REG
        return WALK_CONTINUE
    .endif
    glob_match qword [rbx + Job.pattern], r12
    .if rax == 0
        return WALK_CONTINUE
    .endif
    read_file qword [path]
    .if rax < 0
        return WALK_CONTINUE            ; unreadable file: skip it
    .endif
    mov r12, rax
    mem_count r12, rdx, 10              ; the lines: newline bytes (SIMD)
    mov r13, rax
    free_file r12
    add [rbx + Job.lines], r13
    inc qword [rbx + Job.files]
    print "%6d %s\n", r13, qword [path]
    return WALK_CONTINUE
endproc

_start:
    args_init
    arg 1
    .if rax == 0
        fail "usage: countlines DIR [PATTERN]"
    .endif
    mov rbx, rax
    lea rax, [default_pattern]
    mov [job + Job.pattern], rax
    arg 2
    .if rax
        mov [job + Job.pattern], rax
    .endif
    dir_walk rbx, visit, job
    mov rbx, rdx                        ; errors
    print "%6d lines in %d files\n", qword [job + Job.lines], qword [job + Job.files]
    .if rbx
        quit 1
    .endif
    quit 0

section .rodata
default_pattern: db "*.asm", 0
```
```text
$ countlines apps/snake
   406 apps/snake/src/main.asm
   245 apps/snake/src/game.asm
   148 apps/snake/src/draw.asm
   799 lines in 3 files
```

What the callback does, step by step:
1. **Errors first.** `type < 0` means a directory could not be read (`-EACCES`, ...); `path` names it. Report it and return `WALK_CONTINUE` to carry on (or `WALK_STOP` to give up). [[dir_walk]] also counts the errors and returns the count in `rdx`: `countlines` uses it for its exit status, like `find`.
2. **Directories: enter or skip.** Returning `WALK_SKIP` for a directory keeps the walk out of it. Skipping by depth works the same way: `.if qword [depth] == 2` → `WALK_SKIP` stops two levels down.
3. **Files: pick by name.** [[path_base]] gives the name inside the path, [[glob_match]] tests it. [[path_ext]] with [[str_eq]] works too for one extension.
4. **Do the work** with the path: [[read_file]], [[file_size]], `sys_open` ... The path is valid until the callback returns. Here [[mem_count]] counts the newline bytes of the whole file at once.

The same program with another pattern, over all the kit's programs:

```text
$ countlines apps '*.inc'
    26 apps/httpd/include/httpd.inc
    44 apps/breakout/include/breakout.inc
    41 apps/nkdu/include/nkdu.inc
    23 apps/view/include/view.inc
    18 apps/notes/include/notes.inc
    36 apps/snake/include/snake.inc
    31 apps/todo/include/todo.inc
    70 apps/dupes/include/dupes.inc
   289 lines in 8 files
$ countlines /nonexist; echo "exit=$?"
countlines: cannot read /nonexist
     0 lines in 0 files
exit=1
```

## Method 3: totals and deleting, after each directory
Some work can only be done *after* a directory's contents: adding up the size of everything below it, removing it once it is empty. Give [[dir_walk]] the flag `WALK_POST` and each directory gets a second call when all inside it is done, with `.after` = 1 in the **walk entry**, the 5th argument (an `NkWalkEntry`, see [[dir_walk#The walk entry]]). The entry also carries a value per directory: what a directory's call stores in `.data` comes back as `.parent` in the calls of everything inside it, and as `.data` in its own after call. So a directory's call makes a counter, every entry adds to its parent's, and the after call has the total:

```nasm
proc sizes, path, type, depth, ctx, ent ; (the full program: dutree in dir_walk)
    uses rbx, r12
    local st:Stat_size                  ; a struct stat (syscalls.inc)
    mov rbx, [ent]                      ; NkWalkEntry*
    .if qword [rbx + NkWalkEntry.after] != 0
        mov r12, [rbx + NkWalkEntry.data]   ; this directory's counter
        print "%d\t%s\n", qword [r12], qword [path]
        mov rax, [r12]
        mov rcx, [rbx + NkWalkEntry.parent]
        .if rcx != 0
            add [rcx], rax              ; into the parent's total
        .endif
        return WALK_CONTINUE
    .endif
    lea r12, [st]                       ; relative to the open directory
    sys_fstatat qword [rbx + NkWalkEntry.dirfd], qword [rbx + NkWalkEntry.name], r12, AT_SYMLINK_NOFOLLOW
    ; a directory: mem_alloc a counter, store it in [rbx + NkWalkEntry.data]
    ; anything else: add [st + Stat.st_size] to the counter in .parent
    ...
```
`dir_walk PATH, sizes, 0, WALK_POST` runs it; [[dir_walk_parallel]] takes the same flag (`pdutree` there is this program on all CPUs, with [[atomic_add]]).

### Removing a tree
Deleting is the same pattern: files in their call, a directory in its after call, each with `unlinkat` relative to `.dirfd`. [[remove_tree]] does it, with the care `rm -r` needs (links never followed, `.` `..` `/` refused, go on after a failure, `REMOVE_XDEV` to stay on one file system):

```nasm
    remove_tree "build"                 ; rax = 0 or the first -errno
    mov rbx, rdx                        ; how many entries stayed
```

## Things to know
- **Order.** Entries come in the file system's order (the same as `find` and `ls -U`). To sort, collect the paths in a [[vec.inc|vec]] (copies, not the borrowed pointers) and sort it after the walk with [[vec_sort]] and a comparison that calls [[str_cmp]].
- **Symbolic links** are reported as `DT_LNK` and never followed, so link loops are harmless. To follow one on purpose, check it with [[is_dir]] and start another `dir_walk` on it (and guard against loops yourself).
- **Stopping early.** Return `WALK_STOP`: [[dir_walk]] closes everything and returns 1. Searching for the first file named `Makefile` is a callback that returns `WALK_STOP` when it sees it.
- **Sizes for people.** [[fmt_size]] (or [[buf_size]]) writes a byte count as `4.5 KiB`, `1.0 MiB` ...; [[Application - nkdu]] is a whole disk-usage browser built on this walk.
- **Very deep or very long.** Paths of `PATH_MAX` (4096) bytes or more and trees more than 512 levels deep are reported (`-ENAMETOOLONG`, `-ELOOP`) and left out; everything else is walked.
- **Changing the tree while walking.** Deleting the file the callback was just given is safe. To delete a whole tree, use [[remove_tree]] (or `WALK_POST`, Method 3): a directory can only be removed after its contents.
- **Patterns on whole paths.** [[glob_match]]'s `*` also matches `/`, so `src/*.asm` tested on a whole path matches `src/lib/x.asm` too. Usually you want the name only, as above.

## See also
- [[dir.inc]], [[dir_walk]], [[dir_walk_parallel]], [[remove_tree]], [[dir_next]], [[glob_match]]
- [[Application - ff]]: a `find` built this way; [[Application - nkdu]]: disk usage, with `WALK_POST` on all CPUs
- [[Recipe - Use All CPU Cores]]: the walk on all CPUs ([[dir_walk_parallel]])
- [[Recipe - Read a File Line by Line]]: for the files you found
- [[Recipe - Process Command-Line Arguments]]
