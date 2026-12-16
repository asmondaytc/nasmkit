---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# print_sdec

Print a 64-bit value to stdout as a signed decimal number: a `-` sign for negative values, no sign for zero and positive values.

## Syntax
```nasm
print_sdec VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `VALUE` | the number to print, read as signed two's complement (−9223372036854775808 to 9223372036854775807) | register, immediate (signed 32-bit range, sign-extended), label, `equ` constant, `qword [mem]` |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- The text is written to stdout with one `write` system call. No newline.
- `rax` = the `write` result (bytes written or `-errno`).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    print_sdec -42
    print_nl
    mov rax, 0x8000000000000000 ; most negative 64-bit value
    print_sdec rax
    print_nl
    mov rax, -1
    print_sdec rax              ; same bits print_udec shows as 18446744073709551615
    print_nl
    sys_exit 0
```
```text
-42
-9223372036854775808
-1
```

## Notes
- The most negative value, `0x8000000000000000`, prints correctly. Negating it gives the same bit pattern, which the unsigned conversion then reads as 9223372036854775808.
- The whole 64-bit register is used. A 32-bit result in `eax` must be sign-extended first: `movsxd rax, eax` (or `cdqe`). Otherwise `-1` in `eax` prints as `4294967295`.
- System calls return `-errno` in `rax`; `print_sdec` shows it as e.g. `-2`. [[eprint_errno]] shows the text instead.
- No `+` sign and no padding.

## Under the hood
```nasm
    push STDOUT
    push VALUE
    pop rsi
    pop rdi
    call nk_fput_sdec     ; writes '-' then the digits of -value when value < 0
```
See [[nk_fput_sdec]].

## See also
- [[eprint_sdec]]: same, to stderr
- [[print_udec]]: unsigned
- [[print_hex]]
- [[Registers and Calling Conventions]]
