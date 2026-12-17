---
tags: [layer]
---
# fmt.inc

Formatted output in the style of C's `printf`: numbers in any base, padded columns, strings, doubles, all in one line of source and one `write` system call.

```nasm
%include "fmt.inc"
    print "%-10s %6d %10.2f\n", rsi, rax, qword [price]
```

## When to use it
- Whenever a line of output mixes text and values. One `print` replaces a chain of [[print_lit]], [[print_udec]], [[print_cstr]] and [[print_nl]] calls, and makes one system call instead of several.
- [[sprint]] when the text is needed in memory: a file name, a message for GTK or ncurses, a line to send over a socket.
- The single-purpose macros in [[io.inc]] stay useful when a program prints one number and nothing else, and in code that must not touch `xmm` registers.

## What it includes and needs
- Includes [[syscalls.inc]], [[io.inc]] and [[proc.inc]]: [[quit]], [[or_die]], [[fail]], [[print_lit]], the other `io.inc` macros and [[proc]], `.if`, `.while` … are available with `fmt.inc` alone. It does not include [[str.inc]]; include that too if you use its macros.
- Runtime: `lib/fmt.asm` and `lib/fmtsize.asm` in `libnasmkit.a` ([[nk_vfprint]], [[nk_vsprint]], [[nk_fmt_size]]), linked automatically by [[Building with nkbuild|nkbuild]].
- No libc. Works in `_start` programs and in `main` programs.

## Macros
| Macro | Writes to | Returns in `rax` |
|---|---|---|
| [[print]] `FMT, args…` | stdout | bytes written, or `-errno` |
| [[eprint]] `FMT, args…` | stderr | bytes written, or `-errno` |
| [[fprint]] `FD, FMT, args…` | any file descriptor | bytes written, or `-errno` |
| [[sprint]] `BUF, SIZE, FMT, args…` | memory, zero-terminated | full length of the text (`>= SIZE`: cut) |
| [[fmt_size]] `BUF, BYTES` | memory (`FMT_SIZE_MAX` = 16 bytes), zero-terminated: a size for people, `4.5 KiB` | length of the text |

The conversions (`%d %u %x %X %o %b %p %c %s %S %f %e %%`), flags (`- 0 + space`), width, precision and escapes (`\n \t \r \e \\ \0`) are listed in [[print]].

## A complete program
```nasm
; fmt_layer.asm - a formatted table: widths, alignment, doubles
%include "fmt.inc"

section .data
names:  dq n1, n2, n3
counts: dq 12, 1500, 7
prices: dq 2.5, 0.125, 1999.99
n1: db "bolts", 0
n2: db "washers", 0
n3: db "drill", 0

section .text
global _start
_start:
    print "%-10s %6s %10s\n", h_item, h_qty, h_price
    xor ebx, ebx
.row:
    print "%-10s %6d %10.2f\n", qword [names + rbx*8], qword [counts + rbx*8], qword [prices + rbx*8]
    inc rbx
    cmp rbx, 3
    jb .row
    sys_exit 0

section .rodata
h_item:  db "item", 0
h_qty:   db "qty", 0
h_price: db "price", 0
```
```text
item          qty      price
bolts          12       2.50
washers      1500       0.12
drill           7    1999.99
```

`0.125` printed with `%.2f` gives `0.12`: an exact tie, rounded to even, as C does.

## Things to know
- Arguments are 64-bit values: integers, addresses, or the bit pattern of a double (`qword [mem]`, or `movq rax, xmm0`). Up to 10 per call; `%S` uses two.
- The format is not checked against the arguments. A `%s` given a number reads memory at that number and usually crashes.
- Output is never held in a buffer between calls, so it cannot come out in a different order from [[print_lit]] and [[sys_write]] output, and there is nothing to flush before exiting.
- `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` and `xmm0`–`xmm7` are overwritten ([[Clobbered Registers]]).
- The names do not clash with libc: `print` is not `printf`. A C program can use both ([[print#Notes]]).
- Doubles round exactly like glibc; `make test` checks this on about 2000 random values every run.

## See also
- [[print]], [[eprint]], [[fprint]], [[sprint]], [[fmt_size]]
- [[io.inc]], [[str.inc]]
- [[libnasmkit Routines]]
