---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_sdec

Append a signed number in decimal (a `-` for negative values).

## Syntax
```nasm
buf_sdec B, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `N` | the value, −2⁶³ to 2⁶³−1 | immediate, register, `qword [mem]` |

## Result
- The digits, with a leading `-` if `N` is negative, are appended.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_sdec.asm - temperatures with their sign
%include "buf.inc"

section .data
temps:  dq 12, -3, 0, -40
section .bss
b:      resb NkBuf_size

section .text
global _start
_start:
    xor ebx, ebx
.each:
    buf_sdec b, [temps + rbx*8]
    buf_str b, " C  "
    inc rbx
    cmp rbx, 4
    jb .each
    mov rax, 0x8000000000000000     ; the most negative value
    buf_sdec b, rax
    buf_byte b, 10
    buf_write b, STDOUT
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_sdec
12 C  -3 C  0 C  -40 C  -9223372036854775808
```

## Notes
- No `+` for positive values; [[buf_print]] with `%+d` gives one.

## Under the hood
[[nk_buf_sdec]] negates a negative value and shares the digit loop of [[nk_buf_udec]].

## See also
- [[buf_udec]], [[buf_print]], [[print_sdec]], [[buf.inc]]
