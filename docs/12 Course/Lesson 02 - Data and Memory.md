---
tags: [course, lesson]
---
# Lesson 02 - Data and Memory

**Goal:** put data in memory, read and change it, and understand addresses, sizes and byte order.

**You need:** [[Lesson 01 - The First Program]].

## 1. Three kinds of data

Memory is a long row of numbered bytes. A **label** is a name for one of those numbers (an address). Data goes into **sections** ([[Sections and Data]]):

| Section | Holds | Writable? | Defined with |
|---|---|---|---|
| `.rodata` | constants, text | no (writing crashes) | `db`, `dw`, `dd`, `dq` |
| `.data` | variables with a starting value | yes | `db`, `dw`, `dd`, `dq` |
| `.bss` | variables that start at zero | yes | `resb`, `resw`, `resd`, `resq` |

`db` is 1 byte, `dw` 2, `dd` 4, `dq` 8 ([[Data Definition Pseudo-instructions]]). `resb 64` reserves 64 zero bytes without storing them in the program file.

```nasm
; ex_sections.asm - the three kinds of data, and changing memory
%include "syscalls.inc"

section .rodata                 ; read-only: constant text
title:      db "sections", 10
title_len   equ $ - title

section .data                   ; initialised and writable
greeting:   db "Hello, world", 10
greet_len   equ $ - greeting

section .bss                    ; zero-filled, writable, takes no file space
buffer:     resb 64

section .text
global _start

_start:
    sys_write STDOUT, title, title_len
    sys_write STDOUT, greeting, greet_len
    mov byte [greeting], 'J'            ; change the first byte in memory
    sys_write STDOUT, greeting, greet_len
    ; copy 5 bytes into the empty buffer, then print them
    mov al, [greeting]
    mov [buffer], al
    mov eax, [greeting + 1]             ; 4 bytes at once
    mov [buffer + 1], eax
    mov byte [buffer + 5], 10
    sys_write STDOUT, buffer, 6
    sys_exit 0
```

```text
sections
Hello, world
Jello, world
Jello
```

Two rules show up here:

- **Square brackets mean "the memory at this address".** `mov al, [greeting]` loads the byte at `greeting`; `mov rsi, greeting` (no brackets) loads the address itself. This is the most important distinction in assembly ([[Effective Addresses]]).
- **The register decides how much is moved.** `al` is 8 bits, so one byte moves; `eax` is 32 bits, so four. When no register is involved, as in `mov byte [greeting], 'J'`, you must write the size (`byte`, `word`, `dword`, `qword`); `nkbuild` warns if you forget ([[Building with nkbuild#The size check]]).

## 2. Byte order

x86-64 is **little-endian**: a number is stored lowest byte first.

```nasm
; ex_bytes.asm - how a 64-bit number is stored: lowest byte first
%include "io.inc"

section .data
number: dq 0x1122334455667788

section .text
global _start

_start:
    print_hex qword [number]            ; the value
    print_nl
    xor ebx, ebx                        ; ebx = 0 (byte offset)
next:
    movzx eax, byte [number + rbx]      ; one byte, zero-extended to rax
    print_hex rax, 2
    print_lit " "
    inc rbx
    cmp rbx, 8
    jne next                            ; (loops come in lesson 4)
    print_nl
    sys_exit 0
```

```text
0x1122334455667788
0x88 0x77 0x66 0x55 0x44 0x33 0x22 0x11 
```

[[MOVZX]] loads one byte and fills the rest of `rax` with zeros. [[print_hex]] prints a number in hex (the 2 asks for at least two digits). The little loop uses a jump; lesson 4 explains loops properly.

## 3. Addresses you compute

An address can be a label plus a register times 1, 2, 4 or 8, plus a constant ([[Addressing Modes]]). That is exactly what tables need:

```nasm
; ex_lookup.asm - a table of pointers: the address of entry i is table + i*8
%include "io.inc"

section .rodata
mon: db "Monday", 0
tue: db "Tuesday", 0
wed: db "Wednesday", 0
thu: db "Thursday", 0
days: dq mon, tue, wed, thu             ; four 8-byte addresses

section .text
global _start

_start:
    mov rbx, 2                          ; which day (counting from 0)
    mov rax, [days + rbx*8]             ; load the pointer stored there
    print_cstr rax
    print_nl
    print_lit "the table starts at "
    print_hex days
    print_lit ", entry 2 is at "
    lea rax, [days + 2*8]               ; lea: the address, not the contents
    print_hex rax
    print_nl
    sys_exit 0
```

```text
Wednesday
the table starts at 0x402022, entry 2 is at 0x402032
```

`days` holds four 8-byte addresses, so entry `i` is at `days + i*8`. `mov rax, [days + rbx*8]` loads the address stored there; [[print_cstr]] prints the zero-terminated text it points to. [[LEA]] computes an address without reading memory. (Your addresses may differ.)

## Exercises

1. Define a string with `db` and print its length, worked out by NASM with `equ $ - label`.
2. Swap two `dq` numbers in memory and print them. (There is no memory-to-memory `mov`.)
3. Store `0xDEADBEEF` with `dd` and print its four bytes in the order they sit in memory.
4. Make a `db` table of the days in each month and print the days of months 2 and 9 (month numbers start at 1).

## Solutions

**1.**

```nasm
; sol1.asm - exercise 1: print a string's length worked out by NASM
%include "io.inc"

section .rodata
text:     db "assembly language"
text_len  equ $ - text                  ; computed when assembling

section .text
global _start

_start:
    print_lit "length: "
    print_udec text_len
    print_nl
    sys_exit 0
```

```text
length: 17
```

**2.** Load both into registers, then store them crosswise.

```nasm
; sol2.asm - exercise 2: swap two numbers in memory
%include "io.inc"

section .data
a: dq 111
b: dq 222

section .text
global _start

_start:
    mov rax, [a]                        ; memory to memory is not possible:
    mov rcx, [b]                        ; go through registers
    mov [a], rcx
    mov [b], rax
    print_lit "a = "
    print_udec qword [a]
    print_lit ", b = "
    print_udec qword [b]
    print_nl
    sys_exit 0
```

```text
a = 222, b = 111
```

**3.** Lowest byte first, so `ef be ad de`:

```nasm
; sol3.asm - exercise 3: the bytes of a dd (32-bit) value in memory order
%include "io.inc"

section .data
value: dd 0xDEADBEEF

section .text
global _start

_start:
    movzx eax, byte [value]
    print_hex rax, 2
    print_lit " "
    movzx eax, byte [value + 1]
    print_hex rax, 2
    print_lit " "
    movzx eax, byte [value + 2]
    print_hex rax, 2
    print_lit " "
    movzx eax, byte [value + 3]
    print_hex rax, 2
    print_nl
    sys_exit 0
```

```text
0xef 0xbe 0xad 0xde
```

**4.** One byte per month, so entry `month` is at `month_days + month - 1`. The value is kept in `r12`, not `rax`: printing changes `rax` (lesson 3 shows why).

```nasm
; sol4.asm - exercise 4: days in a month from a byte table
%include "io.inc"

section .rodata
;              Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec
month_days: db  31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

section .text
global _start

_start:
    mov rbx, 2                          ; month number, 1 = January
    movzx r12d, byte [month_days + rbx - 1]     ; (r12: print keeps it)
    print_lit "month 2 has "
    print_udec r12
    print_lit " days", 10
    mov rbx, 9
    movzx r12d, byte [month_days + rbx - 1]
    print_lit "month 9 has "
    print_udec r12
    print_lit " days", 10
    sys_exit 0
```

```text
month 2 has 28 days
month 9 has 30 days
```

## Going further
- [[Sections and Data]], [[Data Definition Pseudo-instructions]], [[Structures and Alignment]]
- [[Effective Addresses]] and [[Addressing Modes]]: every form of `[...]`
- [[Strings - Length vs NUL-terminated]]

Next: [[Lesson 03 - Arithmetic and Flags]]
