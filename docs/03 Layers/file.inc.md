---
tags: [layer]
file: include/file.inc
---
# file.inc

Whole files and lines of text. Read a whole file into memory with one macro, write a buffer to a file with another, walk a buffer line by line, or read lines from a descriptor (stdin, a pipe, a huge file) through a buffered reader. The routines are in `libnasmkit.a` and use only system calls.

```nasm
%include "io.inc"       ; for or_die and printing (optional)
%include "file.inc"
```

## When to use it
- Reading a configuration or data file: [[read_file]] then [[next_line]].
- Writing a result file in one step: [[write_file]].
- Processing stdin or a pipe line by line, or a file too big for memory: [[reader_init]] and [[read_line]].
- For byte-level control (seek, partial reads, sockets) use the `sys_*` macros of [[syscalls.inc]].

## What it includes
- [[syscalls.inc]], [[io.inc]] and [[proc.inc]], so [[jerr]], [[or_die]], [[strlen]], the `print_*` macros and [[proc]], `.if`, `.while` … come with it.

## Linking
`nkbuild` always links `libnasmkit.a`; the `file.o` object is pulled in when you use one of these macros. No libc needed. See [[Building with nkbuild#Linking rules]].

## Registers
All macros call System V routines: they clobber **rax, rcx, rdx, rsi, rdi, r8–r11** and preserve rbx, rbp, r12–r15. Several return a second value in `rdx` and a flag in `rcx`; copy them before the next macro call.

## Macros
| Macro | What it does |
|---|---|
| [[read_file]] | read a whole file: `rax` = NUL-terminated writable copy (or -errno), `rdx` = size |
| [[free_file]] | release a buffer returned by `read_file` |
| [[write_file]] | create or truncate a file (mode 0644) and write a whole buffer; `rax` = 0 or -errno |
| [[next_line]] | next line of a buffer in memory: `rax` = start (0 at end), `rdx` = length, `rcx` = 1 if a newline ended it |
| [[reader_init]] | set up an `NkReader` on a file descriptor |
| [[read_line]] | next line from an `NkReader`: `rax` = line (0 at end, -errno on error), `rdx` = length, `rcx` = newline flag |

## The NkReader structure
[[read_line]] keeps its state and a 64 KiB buffer in an `NkReader` that you reserve, normally in `.bss`:
```nasm
section .bss
rd: resb NkReader_size          ; 32 + 65536 bytes
```
| Field | Offset | Meaning |
|---|---|---|
| `NkReader.fd` | 0 | the file descriptor |
| `NkReader.pos` | 8 | index of the next unread byte in `buf` |
| `NkReader.len` | 16 | number of valid bytes in `buf` |
| `NkReader.eof` | 24 | non-zero once `read` returned 0 |
| `NkReader.buf` | 32 | the buffer, `NK_READER_BUFSZ` (65536) bytes |

You never need the fields; they are listed for debugging. `NK_READER_BUFSZ` is in [[File and IO Constants]]. A line longer than the buffer comes back in 65536-byte pieces with `rcx` = 0.

## Externs
From `lib/file.asm`: [[nk_read_file]], [[nk_free_file]], [[nk_write_file]], [[nk_next_line]], [[nk_reader_init]], [[nk_read_line]]. See [[libnasmkit Routines]].

## Minimal program
```nasm
; l_file.asm - file.inc: write a file, read it back, number its lines
%include "io.inc"
%include "file.inc"

cstr path, "notes.txt"

section .rodata
text:     db "alpha", 10, "beta", 10, "gamma"      ; no newline at the end
text_len  equ $ - text

section .bss
cursor: resq 1

section .text
global _start
_start:
    write_file path, text, text_len     ; rax = 0 or -errno
    or_die "write_file"

    read_file path                      ; rax = data, rdx = size
    or_die "read_file"
    mov r12, rax                        ; keep the buffer for free_file
    mov [cursor], rax
    xor ebx, ebx                        ; rbx = line number
.line:
    next_line cursor                    ; rax = line, rdx = length
    test rax, rax
    jz .done
    inc rbx
    mov r13, rax
    mov r14, rdx
    print_udec rbx
    print_lit ": "
    sys_write STDOUT, r13, r14
    print_nl
    jmp .line
.done:
    free_file r12
    sys_exit 0
```
```text
1: alpha
2: beta
3: gamma
```
The last line has no newline in the file; [[next_line]] still returns it (with `rcx` = 0).

## Notes
- [[read_file]] works for files that report size 0, such as those in `/proc`: the buffer grows with `mremap` as data arrives.
- The buffer from `read_file` is private and writable: you may modify it in place (for example, replace newlines with 0 to make C strings).
- The line pointers from [[read_line]] point into the reader's buffer and are valid only until the next `read_line`.
- Lines are not NUL-terminated: use pointer + length with [[sys_write]], not [[print_cstr]].

## See also
- [[Recipe - Read a File Line by Line]]
- [[Example - wc]], [[Example - cat]]
- [[io.inc]], [[syscalls.inc]]
- [[Strings - Length vs NUL-terminated]]
