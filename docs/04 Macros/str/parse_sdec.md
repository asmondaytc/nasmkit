---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# parse_sdec

Read a signed decimal number from text: `rax` = the value, `rdx` = where the number ended.

## Syntax
```nasm
parse_sdec PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | address of the text | label, register, `qword [mem]` |

## Result
- An optional `+` or `-`, then decimal digits, are read.
- `rax` = the value (negative for `-`).
- `rdx` = address of the first byte after the number.
- If there are no digits (also `"-"` or `"+x"`), `rax` = 0 and `rdx` = `PTR`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A summing program that rejects anything that is not exactly a number:

```nasm
; parse_sdec.asm - signed numbers from the command line, with checking
%include "str.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv
    mov r14, 1
    xor r15d, r15d              ; sum
.next:
    cmp r14, r12
    jae .done
    mov rbx, [r13 + r14*8]
    parse_sdec rbx
    cmp rdx, rbx                ; rdx == start: no digits at all
    je .bad
    cmp byte [rdx], 0           ; something after the digits
    jne .bad
    add r15, rax
    inc r14
    jmp .next
.bad:
    eprint "not a number: %s\n", rbx
    sys_exit 1
.done:
    print "sum = %d\n", r15
    sys_exit 0
```
Run as `./build/parse_sdec 10 -3 +25`, then `./build/parse_sdec 4 12abc`:
```text
sum = 32
not a number: 12abc
```

## Notes
- **Checking:** `rdx == PTR` means "no number here"; `byte [rdx] != 0` means there is something after it. Check both for "the whole argument is a number".
- Leading blanks are not skipped; trim first with [[str_trim]] or split with [[next_token]].
- **No overflow check:** more than 19 digits wrap around silently (the result is the value modulo 2⁶⁴).
- [[parse_udec]] (in [[io.inc]]) reads unsigned numbers without a sign; [[parse_hex]] reads hexadecimal.

## Under the hood
[[nk_parse_sdec]] handles the sign, then multiplies by 10 and adds each digit.

## See also
- [[parse_hex]], [[parse_udec]], [[sprint]] (the reverse)
- [[Recipe - Process Command-Line Arguments]], [[str.inc]]
