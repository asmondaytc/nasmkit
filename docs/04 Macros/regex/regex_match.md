---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_match

Does the whole string match the pattern? For checking the format of input: a name, a number, a date.

## Syntax
```nasm
regex_match H, CSTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | a handle from [[regex_compile]] | label, register, `qword [mem]` |
| `CSTR` | a NUL-terminated string | label, register, `qword [mem]`, string literal |

## Result
- `rax` = 1 if the pattern matches all of `CSTR`, from its first byte to the NUL; else 0 (`-ENOMEM` as in [[regex_search]]).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0, xmm1 (`ymm0`, `ymm1` on AVX2: [[mem_chr]] is used inside), flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_match.asm - check input formats: the WHOLE string must match
%include "regex.inc"
%include "fmt.inc"

section .data
words: dq w1, w2, w3, w4, w5, 0
w1: db "count_2", 0
w2: db "2count", 0
w3: db "-17", 0
w4: db "0x1F", 0
w5: db "12 apples", 0

section .bss
ident:  resq 1
number: resq 1

section .text
global _start
_start:
    regex_compile "[A-Za-z_]\w*", 0
    mov [ident], rax
    regex_compile "-?\d+|0x[0-9a-f]+", REGEX_ICASE
    mov [number], rax
    xor r12d, r12d
.next:
    mov rbx, [words + r12 * 8]
    test rbx, rbx
    jz .done
    regex_match qword [ident], rbx
    mov r13, rax
    regex_match qword [number], rbx
    print "%-10s name %d  number %d\n", rbx, r13, rax
    inc r12
    jmp .next
.done:
    sys_exit 0
```
```text
count_2    name 1  number 0
2count     name 0  number 0
-17        name 0  number 1
0x1F       name 0  number 1
12 apples  name 0  number 0
```

## Notes
- Like Python's `re.fullmatch`: no need for `^...$`, and the alternatives are tried until one covers the whole string (`-?\d+|0x[0-9a-f]+` accepts `0x1F` although `\d+` alone would stop after the `0`).
- For a buffer with a length, or to get the groups, use [[regex_exec]] and check that the match runs from 0 to the length (a pattern ending in `\Z` and starting with `\A` makes the search find only whole matches).

## Under the hood
[[nk_regex_match]] takes the length with [[strlen]] and runs the Pike VM with threads started only at offset 0 and a match counted only at the end.

## See also
- [[regex_search]], [[regex_exec]]
- [[regex.inc]]
