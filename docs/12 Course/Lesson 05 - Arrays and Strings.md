---
tags: [course, lesson]
---
# Lesson 05 - Arrays and Strings

**Goal:** walk through arrays and strings with an index or a pointer, change them in place, and then use `str.inc` for the everyday jobs.

**You need:** [[Lesson 04 - Decisions and Loops]].

## 1. Arrays: base + index × size

An array is elements side by side. Element `i` of an array of 8-byte numbers is at `base + i*8`, and x86-64 computes that inside the instruction ([[Addressing Modes]]):

```nasm
; array_raw.asm - sum, smallest and largest of an array, by hand
%include "fmt.inc"

section .data
numbers: dq 12, -5, 33, 7, 0, -19, 21, 8
COUNT    equ ($ - numbers) / 8          ; 8 bytes per number

section .text
global _start

_start:
    xor ebx, ebx                ; sum
    mov r12, [numbers]          ; smallest so far = first element
    mov r13, r12                ; largest so far
    xor ecx, ecx                ; index i
loop_top:
    mov rax, [numbers + rcx*8]  ; element i: base + index * 8
    add rbx, rax
    cmp rax, r12
    jge not_smaller             ; signed compare: jge, jl ...
    mov r12, rax
not_smaller:
    cmp rax, r13
    jle not_larger
    mov r13, rax
not_larger:
    inc rcx
    cmp rcx, COUNT
    jb loop_top
    print "sum %d, smallest %d, largest %d\n", rbx, r12, r13
    sys_exit 0
```

```text
sum 57, smallest -19, largest 33
```

- `COUNT equ ($ - numbers) / 8`: NASM counts the elements for you.
- `[numbers + rcx*8]`: the scale can be 1, 2, 4 or 8, matching byte, word, dword and qword elements.
- The numbers are signed, so the comparisons use `jge` / `jle`. With `jae` / `jbe`, −19 would count as a huge number.
- [[print]] formats several values at once: `%d` is a signed decimal.

## 2. Strings: count until the zero

A C-style string ends with a 0 byte; nothing stores its length ([[Strings - Length vs NUL-terminated]]). Finding the length means scanning:

```nasm
; strlen_raw.asm - the length of a NUL-terminated string, by hand
%include "fmt.inc"

section .rodata
text: db "count my letters", 0

section .text
global _start

_start:
    lea rsi, [text]
    xor ecx, ecx                ; length so far
.scan:
    cmp byte [rsi + rcx], 0     ; the terminating zero byte?
    je .done
    inc rcx
    jmp .scan
.done:
    mov rbx, rcx
    print "by hand: %d\n", rbx
    strlen text                 ; the same with the io.inc macro
    print "strlen:  %d\n", rax
    sys_exit 0
```

```text
by hand: 16
strlen:  16
```

Labels starting with a dot (`.scan`, `.done`) are **local**: they belong to the label before them, so many functions can each have a `.done` ([[Labels and Symbols]]). [[strlen]] is the macro version.

## 3. Changing a string in place

Two pointers, one from each end, swapping as they move inward. The string must be in `.data`: text in `.rodata` (and literals given to macros) is read-only, and writing it crashes.

```nasm
; reverse.asm - reverse a string in place: swap from both ends inward
%include "fmt.inc"

section .data
text: db "stressed", 0              ; .data: writable

section .text
global _start

_start:
    strlen text
    lea rsi, [text]                 ; left end
    lea rdi, [text + rax - 1]       ; right end
.swap:
    cmp rsi, rdi
    jae .done                       ; the ends met
    mov al, [rsi]
    mov dl, [rdi]
    mov [rsi], dl
    mov [rdi], al
    inc rsi
    dec rdi
    jmp .swap
.done:
    print "%s\n", text
    sys_exit 0
```

```text
desserts
```

`jae` compares the two addresses unsigned, which is right for addresses.

## 4. The same jobs with str.inc

[[str.inc]] has the routines you would otherwise rewrite in every program: copying with a size limit, case changes, searching, splitting:

```nasm
; strings_inc.asm - the same kind of work with str.inc
%include "proc.inc"
%include "fmt.inc"
%include "str.inc"

section .data
cursor: dq csv
csv:    db "red,green,,blue", 0

section .bss
buf: resb 32

section .text
global _start

_start:
    str_copy buf, "Hello, World", 32        ; copy into writable memory
    str_upper buf
    print "upper: %s\n", buf
    str_find buf, "WORLD"
    lea rcx, [buf]
    sub rax, rcx
    print "WORLD starts at offset %d\n", rax
    .while 1
        next_token cursor, ","
        .break rax == 0
        print "token [%S]\n", rax, rdx      ; %S: pointer + length
    .endw
    sys_exit 0
```

```text
upper: HELLO, WORLD
WORLD starts at offset 7
token [red]
token [green]
token [blue]
```

- [[str_copy]] copies into writable memory and never writes past the buffer size.
- [[str_find]] returns the address of the match; subtracting the start gives the offset.
- [[next_token]] walks a string token by token without changing it; it returns a pointer and a length, which `%S` prints. Empty tokens (`,,`) are skipped.
- A double-quoted literal given to a macro becomes a pointer to that text ([[How Macro Arguments Are Passed]]).

For bytes whose length you know (a buffer read from a file, a line from [[read_line]]), the `mem_` routines search without needing a 0 byte: [[mem_find]] finds a byte sequence, [[mem_chr]] a single byte, [[mem_count]] counts one (the newlines of a text). They work 16 or 32 bytes at a time; [[Lesson 14 - SIMD, Many Numbers at Once]] shows how.

## Exercises

1. Count the vowels in "The quick brown fox jumps over the lazy dog".
2. Find the index of the largest number in an array (the first one if it appears twice).
3. Write `is_palindrome(str)` and test it on "level", "rotor", "nasm" and "a".
4. Encrypt a string in place with a Caesar shift of 3 (letters only, keep case, wrap z → c).
5. Sort an array of 8 signed numbers with bubble sort and print it.

## Solutions

**1.** `or al, 0x20` turns an ASCII capital into lower case (and leaves lower case alone), so one set of comparisons covers both. A condition can join comparisons with `||`.

```nasm
; sol1.asm - exercise 1: count the vowels in a string
%include "proc.inc"
%include "fmt.inc"

section .rodata
text: db "The quick brown fox jumps over the lazy dog", 0

section .text
global _start

_start:
    lea rsi, [text]
    xor ebx, ebx                    ; vowels
    .while byte [rsi] != 0
        movzx eax, byte [rsi]
        or al, 0x20                 ; lower case (for letters)
        .if al == 'a' || al == 'e' || al == 'i' || al == 'o' || al == 'u'
            inc rbx
        .endif
        inc rsi
    .endw
    print "%d vowels\n", rbx
    sys_exit 0
```

```text
11 vowels
```

**2.** Remember the index, not the value; compare with `>` so equal values do not replace it.

```nasm
; sol2.asm - exercise 2: where is the largest number?
%include "proc.inc"
%include "fmt.inc"

section .data
numbers: dq 4, 81, -3, 99, 17, 99, 2
COUNT    equ ($ - numbers) / 8

section .text
global _start

_start:
    xor ebx, ebx                    ; index of the largest so far
    mov rcx, 1
    .while rcx u< COUNT
        mov rax, [numbers + rcx*8]
        .if rax > [numbers + rbx*8] ; strictly larger: the first 99 wins
            mov rbx, rcx
        .endif
        inc rcx
    .endw
    print "largest is %d at index %d\n", qword [numbers + rbx*8], rbx
    sys_exit 0
```

```text
largest is 99 at index 3
```

**3.** The two-pointer walk again, stopping at the first mismatch. (`check` is a NASM macro to repeat the test; `%-10s` pads the word to 10 columns.)

```nasm
; sol3.asm - exercise 3: is it a palindrome?
%include "proc.inc"
%include "fmt.inc"

section .text
global _start

; is_palindrome(str) -> rax = 1 or 0
proc is_palindrome, str
    strlen qword [str]
    mov rsi, [str]
    lea rdi, [rsi + rax - 1]
    .while rsi u< rdi
        mov al, [rsi]
        .if al != [rdi]
            return 0
        .endif
        inc rsi
        dec rdi
    .endw
    return 1
endproc

%macro check 1
    invoke is_palindrome, %1
    print "%-10s %d\n", %1, rax
%endmacro

_start:
    check "level"
    check "rotor"
    check "nasm"
    check "a"
    sys_exit 0
```

```text
level      1
rotor      1
nasm       0
a          1
```

**4.** Map a letter to 0–25, add 3, wrap with one subtraction, map back. The string is in `.data`, so it can be changed.

```nasm
; sol4.asm - exercise 4: Caesar cipher, shift 3 (letters only)
%include "proc.inc"
%include "fmt.inc"

section .data
text: db "Attack at Dawn, xyz!", 0

section .text
global _start

_start:
    lea rsi, [text]
    .while byte [rsi] != 0
        movzx eax, byte [rsi]
        .if al u>= 'a' && al u<= 'z'
            sub al, 'a' - 3             ; 0..25, shifted
            .if al u>= 26
                sub al, 26              ; wrap around
            .endif
            add al, 'a'
        .elseif al u>= 'A' && al u<= 'Z'
            sub al, 'A' - 3
            .if al u>= 26
                sub al, 26
            .endif
            add al, 'A'
        .endif
        mov [rsi], al
        inc rsi
    .endw
    print "%s\n", text
    sys_exit 0
```

```text
Dwwdfn dw Gdzq, abc!
```

**5.** Each pass moves the largest remaining number to the end, so each pass can stop one element earlier.

```nasm
; sol5.asm - exercise 5: bubble sort an array of 8 numbers
%include "proc.inc"
%include "fmt.inc"

section .data
numbers: dq 42, -7, 15, 0, 99, -30, 8, 15
COUNT    equ ($ - numbers) / 8

section .text
global _start

_start:
    mov rbx, COUNT - 1                  ; passes left
    .while rbx u> 0
        xor ecx, ecx
        .while rcx u< rbx
            mov rax, [numbers + rcx*8]
            mov rdx, [numbers + rcx*8 + 8]
            .if rax > rdx               ; signed: out of order, swap
                mov [numbers + rcx*8], rdx
                mov [numbers + rcx*8 + 8], rax
            .endif
            inc rcx
        .endw
        dec rbx
    .endw
    xor ebx, ebx
    .while rbx u< COUNT
        print "%d ", qword [numbers + rbx*8]
        inc rbx
    .endw
    print_nl
    sys_exit 0
```

```text
-30 -7 0 8 15 15 42 99 
```

## Going further
- [[Addressing Modes]], [[Effective Addresses]], [[MOVZX]], [[MOVSX]]
- [[str.inc]] and its macros; [[Strings - Length vs NUL-terminated]]
- String instructions: [[MOVS]], [[STOS]], [[SCAS]] with [[REP]]

Next: [[Lesson 06 - Functions and the Stack]]
