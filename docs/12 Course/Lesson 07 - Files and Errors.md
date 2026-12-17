---
tags: [course, lesson]
---
# Lesson 07 - Files and Errors

**Goal:** read and write files, and handle what goes wrong the way real programs do: report it clearly, and keep going when that makes sense.

**You need:** [[Lesson 06 - Functions and the Stack]] (procs, `invoke`), and the idea from [[Lesson 01 - The First Program]] that a system call returns its result in `rax`.

The programs are in `course/07-files-and-errors/`, next to a small text file, `sample.txt`:

```text
one fish
two fish
red fish
blue fish
this one has a little star
this one has a little car
```

## 1. Files by hand: open, read, write, close

To Linux a file is opened with [[sys_open]], which returns a small number, the **file descriptor** (fd). [[sys_read]] then copies bytes from the file into memory; it returns how many it copied, and **0 at the end of the file**. [[sys_close]] gives the descriptor back. Standard output is simply fd 1, so [[sys_write]] to `STDOUT` prints.

`raw_cat` prints a file with nothing but these four system calls (`raw_cat.args`: `sample.txt`):

```nasm
; raw_cat.asm - lesson 7: print a file using only system calls
;   raw_cat FILE
; Every step is checked by hand: a negative rax is -errno.

%include "syscalls.inc"

%define BUFSZ 4096

section .bss
buf:    resb BUFSZ

section .text
global _start

_start:
    mov rbx, [rsp]              ; argc
    cmp rbx, 2
    jb .usage
    mov rdi, [rsp + 16]         ; argv[1]: the file name

    ; open(name, O_RDONLY) -> rax = fd, or -errno
    sys_open rdi, O_RDONLY
    test rax, rax
    js .open_failed
    mov r12, rax                ; keep the fd in a callee-saved register

.read_more:
    sys_read r12, buf, BUFSZ    ; rax = bytes read, 0 at the end, or -errno
    test rax, rax
    jz .end_of_file
    js .read_failed
    sys_write STDOUT, buf, rax  ; (a short write is possible; see cat.asm)
    jmp .read_more

.end_of_file:
    sys_close r12
    sys_exit 0

.usage:
    eprint_lit "usage: raw_cat FILE", 10
    sys_exit 2
.open_failed:
    eprint_lit "raw_cat: cannot open the file", 10
    sys_exit 1
.read_failed:
    eprint_lit "raw_cat: read error", 10
    sys_exit 1
```

```text
one fish
two fish
red fish
blue fish
this one has a little star
this one has a little car
```

Read the loop: read up to 4096 bytes, stop at 0, write what was read, repeat. A file bigger than the buffer simply takes several turns. Two details matter:

- The fd lives in `r12`, a **callee-saved** register: the `sys_*` macros overwrite `rax`, `rcx`, `r11` and the argument registers ([[Clobbered Registers]]), but never `r12`.
- `test rax, rax` then `js` jumps when `rax` is **negative**. That is how every system call reports failure.

## 2. Errors are negative numbers

A failed system call returns **minus an error number**: `-2` means `ENOENT` (no such file), `-13` `EACCES` (permission denied), and so on ([[Errno Values]]). [[eprint_errno]] prints the text for the number in `rax`, and [[or_die]] checks, prints and stops in one line:

```nasm
; errors.asm - lesson 7: what the kernel says when things go wrong
; Each call fails on purpose; eprint_errno turns -errno into words.

%include "io.inc"

section .text
global _start

_start:
    sys_open "no-such-file.txt", O_RDONLY
    mov rbx, rax                ; keep -errno: printing changes rax
    print_lit "open a missing file: rax = "
    print_sdec rbx
    print_lit " = "
    mov rax, rbx
    eprint_errno                ; (to stderr)
    eprint_lit 10

    sys_open "/", O_WRONLY      ; a directory cannot be opened for writing
    mov rbx, rax
    print_lit "open / for writing: rax = "
    print_sdec rbx
    print_lit " = "
    mov rax, rbx
    eprint_errno
    eprint_lit 10

    sys_close 999               ; no such file descriptor
    mov rbx, rax
    print_lit "close(999): rax = "
    print_sdec rbx
    print_lit " = "
    mov rax, rbx
    eprint_errno
    eprint_lit 10

    ; or_die: check and stop in one line
    sys_open "no-such-file.txt", O_RDONLY
    or_die "errors: cannot open no-such-file.txt"
    print_lit "not reached", 10
    sys_exit 0
```

```text
open a missing file: rax = -2 = No such file or directory
open / for writing: rax = -21 = Is a directory
close(999): rax = -9 = Bad file descriptor
errors: cannot open no-such-file.txt: No such file or directory (errno 2)
```

Notice `mov rbx, rax` straight after each call: `print_lit` is itself a `write` system call and replaces `rax` with the number of bytes it wrote. **Save a result before printing anything.** `or_die` does it for you, which is why "check right after the call" is the habit to build. The last line shows the whole message `or_die` makes, and the program ends with exit status 1. The details are in [[Error Handling]].

## 3. A whole file at once

Most files are small enough to read in one go. [[read_file]] opens, measures, reads and closes, and hands you the text with a 0 byte after it; [[next_line]] then walks through it line by line without copying (`numbered.args`: `sample.txt`):

```nasm
; numbered.asm - lesson 7: a whole file in memory, line by line
;   numbered FILE      prints the file with line numbers

%include "proc.inc"                ; .if, .while
%include "file.inc"
%include "fmt.inc"
%include "args.inc"

section .bss
cursor: resq 1

section .text
global _start

_start:
    args_init
    arg 1
    .if rax == 0
        fail "usage: numbered FILE"
    .endif
    read_file rax               ; rax = text (NUL-terminated), rdx = size
    or_die "numbered: cannot read the file"
    mov r12, rax                ; keep the buffer to free it later
    mov [cursor], rax
    xor ebx, ebx                ; line number
    .while 1
        next_line cursor        ; rax = line, rdx = its length
        .break rax == 0
        inc rbx
        print "%3d  %S\n", rbx, rax, rdx
    .endw
    free_file r12
    sys_exit 0
```

```text
  1  one fish
  2  two fish
  3  red fish
  4  blue fish
  5  this one has a little star
  6  this one has a little car
```

`%S` prints a string given as **pointer and length**, exactly what `next_line` returns: a line inside the buffer is not followed by a 0 byte, so `%s` would run on into the next line. [[free_file]] gives the memory back. (The `.if` and `.while` here need `%include "proc.inc"`.)

When a file may be huge, or the data comes from a pipe, read it a line at a time with the buffered reader instead: [[reader_init]] and [[read_line]]. Exercise 1 does that.

## Exercises

1. **head.** `head N FILE` prints the first N lines. Use [[read_line]], so that it stops reading as soon as it has enough.
2. **Line counter.** `count FILE...` prints the number of lines of each file. A file that cannot be read gets an error message on stderr with the reason, the others are still counted, and the exit status is 1 if anything failed.
3. **Copy and check.** `copy FROM TO` copies a file with [[read_file]] and [[write_file]], says how many bytes it copied, and then reads the copy back to make sure it is identical ([[mem_eq]]).

## Solutions

### 1. head

```nasm
; sol1_head.asm - lesson 7, exercise 1: head N FILE
; Prints the first N lines of FILE. Reads with the buffered line reader,
; so a huge file is never read further than needed.

%include "proc.inc"                ; .if, .while
%include "file.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size

section .text
global _start

_start:
    args_init
    arg 2
    .if rax == 0
        fail "usage: head N FILE"
    .endif
    sys_open rax, O_RDONLY
    or_die "head: cannot open the file"
    mov r12, rax                ; fd
    arg 1
    parse_udec rax              ; N (0 if not a number)
    mov r13, rax
    reader_init rd, r12
    xor ebx, ebx
    .while rbx u< r13
        read_line rd            ; rax = line, rdx = length, rcx = 1 if \n
        .break rax == 0
        .if rax < 0
            die "head: read error"
        .endif
        print "%S\n", rax, rdx
        inc rbx
    .endw
    sys_close r12
    sys_exit 0
```

With the arguments `3 sample.txt`:

```text
one fish
two fish
red fish
```

The loop condition `rbx u< r13` handles `N = 0` without a special case. `read_line` returns `rax = 0` at the end of the file, so a file shorter than N lines ends the loop too.

### 2. Line counter

```nasm
; sol2_count.asm - lesson 7, exercise 2: count the lines of several files
;   count FILE...    one line per file; a file that cannot be read gets an
;                    error message, the others are still counted; the exit
;                    status is 1 if any file failed

%include "proc.inc"                ; .if, .while
%include "file.inc"
%include "fmt.inc"
%include "args.inc"

section .bss
cursor: resq 1
status: resq 1

section .text
global _start

_start:
    args_init
    mov rbx, 1                  ; argument index
    .while rbx u< [nk_argc]
        arg rbx
        mov r12, rax            ; file name
        read_file r12
        .if rax < 0
            mov r13, rax        ; -errno (print would overwrite rax)
            eprint "count: %s: ", r12
            mov rax, r13
            eprint_errno
            eprint "\n"
            mov qword [status], 1
        .else
            mov r13, rax
            mov [cursor], rax
            xor r14d, r14d
            .while 1
                next_line cursor
                .break rax == 0
                inc r14
            .endw
            print "%6d  %s\n", r14, r12
            free_file r13
        .endif
        inc rbx
    .endw
    quit qword [status]
```

With `sample.txt no-such-file.txt sample.txt`:

```text
     6  sample.txt
count: no-such-file.txt: No such file or directory
     6  sample.txt
```

The error goes to stderr with [[eprint]], the program carries on with the next file, and [[quit]] ends with the saved status. That is how `cat`, `wc` and friends behave. Note again `mov r13, rax` before `eprint`: the -errno would be lost otherwise. With [[errno_str]], which gives the text of an error as a string, the three lines of the message become one: `errno_str r13`, then `eprint "count: %s: %s\n", r12, rax`.

### 3. Copy and check

```nasm
; sol3_copy.asm - lesson 7, exercise 3: copy FROM TO
; Reads FROM whole, writes it to TO, reports the size, and checks the copy
; by reading it back and comparing.

%include "proc.inc"                ; .if, .while
%include "file.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .text
global _start

_start:
    args_init
    arg 2
    .if rax == 0
        fail "usage: copy FROM TO"
    .endif
    mov r15, rax                ; TO
    arg 1
    mov r14, rax                ; FROM
    read_file r14
    or_die "copy: cannot read the source"
    mov r12, rax                ; data
    mov r13, rdx                ; size
    write_file r15, r12, r13
    or_die "copy: cannot write the copy"
    print "copied %d bytes from %s to %s\n", r13, r14, r15
    read_file r15               ; check it
    or_die "copy: cannot read the copy back"
    mov rbx, rax
    .if rdx != r13
        fail "copy: the copy has a different size"
    .endif
    mem_eq rbx, r12, r13
    .if rax
        print "the copy is identical\n"
    .else
        print "the copy differs!\n"
    .endif
    free_file rbx
    free_file r12
    sys_exit 0
```

With `sample.txt build/copy.txt`:

```text
copied 90 bytes from sample.txt to build/copy.txt
the copy is identical
```

[[write_file]] creates or truncates the file and loops until every byte is written (a single `write` may write less than asked: see [[Example - cat]]).

## Going further

- [[file.inc]]: everything about whole files and lines.
- [[dir.inc]]: directories, file sizes and types ([[file_size]], [[is_dir]]), walking a tree, [[remove_tree]]; `struc Stat` in [[syscalls.inc]] names every field that [[sys_stat]] and [[sys_fstat]] fill in.
- [[Recipe - Read a File Line by Line]]: the three ways side by side.
- [[Example - cat]] and [[Example - wc]]: complete tools.
- [[Linux System Calls]]: how `syscall` works underneath the macros.

Next: [[Lesson 08 - Text In, Text Out]]
