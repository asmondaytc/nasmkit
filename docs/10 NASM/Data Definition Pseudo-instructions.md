---
tags: [nasm, reference]
---
# Data Definition Pseudo-instructions

Pseudo-instructions look like instructions but emit data or reserve space instead of machine code: `db`…`dz` (initialised data), `resb`…`resz` (reserved space), `times` and `dup` (repetition), `incbin` (a file's bytes) and `equ` (a constant). For where the data goes, see [[Sections and Directives]] and [[Sections and Data]].

## Initialised data: `db` family

| Directive | Item size | Accepts |
|---|---|---|
| `db` | 1 byte | integers, characters, strings, 8-bit floats |
| `dw` | 2 bytes | integers, strings (padded), 16-bit (half) floats |
| `dd` | 4 bytes | integers, strings, single-precision floats |
| `dq` | 8 bytes | integers, strings, double-precision floats, addresses |
| `dt` | 10 bytes | 80-bit x87 extended floats only |
| `do` | 16 bytes | 128-bit floats, strings |
| `dy` | 32 bytes | strings only (no integer, no float format) |
| `dz` | 64 bytes | strings only |

Items are separated by commas and may mix numbers, characters, strings and expressions:

```nasm
a: db 1, 2, 'xy', 0                 ; 01 02 78 79 00
b: dw 0x1234, 'z'                   ; 34 12 7A 00
c: dd 0x12345678, 1.5               ; 78 56 34 12 00 00 C0 3F
d: dq 0x1122334455667788, 1.5       ; 88 77 ... 11 00 00 00 00 00 00 F8 3F
e: dt 1.5                           ; 00 00 00 00 00 00 00 C0 FF 3F
f: do 1.5                           ; 16-byte quad-precision 1.5
```

- Multi-byte values are stored **little-endian**: lowest byte first.
- A string in `dw`/`dd`/`dq` is padded with zero bytes to a whole number of items. See [[Numbers Characters and Strings#Strings in wider data]].
- `dq label` stores a 64-bit address (with a relocation). `dd label` stores 32 bits and only works in non-PIE programs.
- A number with a decimal point or exponent is a float: `dd 1.5`, `dq 1e-3`. `do 1` (an integer) fails with `integer supplied as 128-bit data`; `dy 1.5` fails with `no 256-bit floating-point format supported`. See [[Floating-point Constants]].
- `db` with no operand warns `no operand for data declaration [-w+db-empty]`.

The label in front of the line names the first byte. NASM does not remember a type: after `count: dd 0`, an instruction must still say `dword [count]` unless a register fixes the size.

## Uninitialised items: `?`

`?` in place of a value reserves an item without giving it a value:

```nasm
section .bss
x:  db ?          ; one byte
y:  dd ?, ?       ; two dwords
```

In `.data` or `.rodata`, `?` becomes zero and NASM warns `` uninitialized space declared in non-BSS section `.data': zeroing [-w+zeroing] ``.

## Reserved space: `resb` family

| Directive | Reserves (× count) |
|---|---|
| `resb` | 1 byte |
| `resw` | 2 bytes |
| `resd` | 4 bytes |
| `resq` | 8 bytes |
| `rest` | 10 bytes |
| `reso` | 16 bytes |
| `resy` | 32 bytes |
| `resz` | 64 bytes |

```nasm
section .bss
buf:    resb 4096         ; a 4 KiB buffer
fds:    resd 2            ; int fds[2] for sys_pipe
reader: resb NkReader_size
```

- Use these in `.bss` (or any `nobits` section). The space costs nothing in the executable file; the kernel zero-fills it when the program starts.
- The count must be a **critical expression**: a constant known on the first pass. A forward-referenced label fails.
- In `.data`, `resb` emits zeros and warns `` uninitialized space declared in non-BSS section `.data': zeroing [-w+zeroing] ``.
- Initialised data in `.bss` is ignored with a warning: `` attempt to initialize memory in BSS section `.bss': ignored [-w+other] ``.

## times

`times N` repeats the rest of the line N times. It works with data **and** instructions:

```nasm
dashes:  times 20 db '-'           ; 20 bytes of '-'
         times 2 dw 1, 2           ; 01 00 02 00 01 00 02 00
         times 4 nop               ; four nop instructions
         times 64 - ($ - $$) db 0  ; pad the section to 64 bytes
```

- The count is a critical expression. `times (b - a) nop` with `b` defined later fails: `non-constant argument supplied to TIMES`.
- Inside a `times`, `$` is the start of the current repetition.
- `times` repeats one line. For several lines, use `%rep` ([[Repetition]]).
- The listing shows `55<rep 4h>` for a repeated line instead of every byte.

## dup

NASM 3.01 accepts the MASM-style `dup` operator inside data directives:

```nasm
k: db 3 dup (0xAA)          ; AA AA AA
l: dw 2 dup (1, 2)          ; 01 00 02 00 01 00 02 00
   db 1, 2 dup (3), 4       ; 01 03 03 04
   db 2 dup 9               ; 09 09   (parentheses optional for one item)
r: db 2 dup (?)             ; two uninitialised bytes
```

Unlike `times`, `dup` can be one item among others on the line. Nesting `dup` inside a `dup` list did not assemble in tests (`` expecting `)' ``); use `times` or `%rep` for that.

## incbin

`incbin` copies a file's bytes into the output:

```nasm
banner:  incbin "greeting.txt"          ; the whole file
part:    incbin "blob.bin", 2, 3        ; skip 2 bytes, then take 3
tail:    incbin "blob.bin", 16          ; skip 16 bytes, take the rest
```

- The file is searched for like a `%include`: current directory, then each `-I` path. nkbuild passes the source file's directory, so a file next to your `.asm` is found. See [[Include Files and Search Paths]].
- The file is added to the dependency list (`-M`, `-MD`), so nkbuild rebuilds when it changes. ([[Building with nkbuild#Incremental builds]])
- A missing file: `` error: `incbin': unable to get length of file `nofile.bin' ``.
- The listing shows `<bin Ah>` (10 bytes) instead of the bytes.

`incbin` is a standard macro in NASM 3 (`%imacro incbin 1-2+`) that calls `%depend` and `%pathsearch` before the primitive form.

## equ

`name equ expression` defines a constant symbol. It reserves no space:

```nasm
msg:     db "hello", 10
msg_len  equ $ - msg          ; 6
BUFSZ    equ 4096
```

`equ` values are fixed (redefining with a different value is an error) and invisible to the preprocessor. See [[Labels and Symbols#Constants with equ]]. For values that change, or that `%if` must see, use `%assign` / `%define` ([[Single-line Macros]]).

## A complete example

<!-- doccheck: skip needs greeting.txt next to it -->
```nasm
; data.asm - db, dw, times, dup, incbin and resb together
%include "io.inc"

section .rodata
banner:     incbin "greeting.txt"         ; the file's bytes, verbatim
banner_len  equ $ - banner
squares:    dw 0, 1, 4, 9, 16, 25         ; six 16-bit words
N_SQUARES   equ ($ - squares) / 2
dashes:     times 20 db '-'               ; 20 bytes, all '-'
            db 10
stars:      db 5 dup ('*'), 10            ; dup: NASM 2.15+ / 3.x syntax

section .bss
buf:        resb 64                       ; 64 bytes, zero at start-up

section .text
global _start
_start:
        sys_write STDOUT, banner, banner_len
        sys_write STDOUT, dashes, 21
        sys_write STDOUT, stars, 6
        movzx   eax, word [squares + 2*5] ; squares[5]
        print_udec rax
        print_nl
        print_udec N_SQUARES
        print_nl
        movzx   eax, byte [buf + 63]      ; .bss is zero-filled
        print_udec rax
        print_nl
        sys_exit 0
```

With `greeting.txt` containing `Hello from a file` and a newline:

```text
Hello from a file
--------------------
*****
25
6
0
```

[[MOVZX]] widens the word and byte loads; [[sys_write]] and [[print_udec]] are nasmkit macros.

## Pitfalls

- **Forgetting the size when using data**: `inc [count]` assembles in NASM 3.01 but picks a size for you. Write `inc dword [count]`. See [[NASM Syntax Basics#Always give a size when no register fixes it]].
- **Reading past a string**: `db "hi"` has no terminator. Add `, 0` for C functions, or use [[cstr]]. See [[Strings - Length vs NUL-terminated]].
- **Big tables in `.data`** make the executable big. Use `.bss` and fill them at run time if they start as zeros.
- **Alignment**: data follows the previous item with no padding. Use `align 8` / `alignb 8` before items that need it. See [[Structures and Alignment]].

## See also
- [[Sections and Data]]
- [[Numbers Characters and Strings]]
- [[Floating-point Constants]]
- [[Structures and Alignment]]
- [[Repetition]]
- [[Labels and Symbols]]
