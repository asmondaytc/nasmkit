---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# utf8_decode

Read one UTF-8 character: its code point and how many bytes it takes. Use it to walk a string character by character instead of byte by byte.

## Syntax
```nasm
utf8_decode PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | address of the character's first byte | register, label, `qword [mem]` |

## Result
- `rax` = the code point (`U+00E9` for `é` is 0xE9), `rdx` = its length in bytes, 1 to 4.
- **Invalid bytes** give `rax` = 0xFFFD (the replacement character) and `rdx` = 1: a stray continuation byte, a byte that can never appear in UTF-8 (0xC0, 0xC1, 0xF5–0xFF), a sequence cut off (by the end of the string, or by any byte that is not a continuation byte), an overlong form (`C0 80` for NUL), a surrogate (U+D800–U+DFFF) or anything above U+10FFFF. A loop therefore always moves on by at least one byte.
- A NUL byte gives `rax` = 0, `rdx` = 1.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; dec.asm - utf8_decode: walk a string character by character
%include "fmt.inc"
%include "str.inc"

cstr text, "Aé日😀", 0xFF, "!"            ; 0xFF is not valid UTF-8

section .text
global _start
_start:
    lea rbx, [text]
    .while byte [rbx] != 0
        utf8_decode rbx
        mov r12, rax                    ; code point
        mov r13, rdx                    ; bytes
        print "U+%04X  %d byte(s)\n", r12, r13
        add rbx, r13                    ; on to the next character
    .endw
    sys_exit 0
```
```text
U+0041  1 byte(s)
U+00E9  2 byte(s)
U+65E5  3 byte(s)
U+1F600  4 byte(s)
U+FFFD  1 byte(s)
U+0021  1 byte(s)
```

## Notes
- It never reads past a NUL: a cut-off sequence stops at the first byte that is not a continuation byte, and NUL is not one. For text with a length and no NUL, make sure the last character is complete, or check `rdx` against the bytes left.
- The rules are the strict ones of the Unicode standard (and of Python's `bytes.decode()`); `make test` checks them against a model on random byte soup with every kind of broken sequence.
- `print "%s"` writes the bytes as they are, so UTF-8 text needs no decoding to be printed; decode when you need to count, measure or change characters.

## Under the hood
```nasm
    ; rdi = PTR
    call nk_utf8_decode                 ; lib/utf8.asm
```

## See also
- [[char_width]], [[str_width]], [[str.inc]]
- [[Strings - Length vs NUL-terminated]]
