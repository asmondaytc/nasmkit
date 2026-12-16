---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_udec

Append an unsigned number in decimal.

## Syntax
```nasm
buf_udec B, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `N` | the value, 0 to 2⁶⁴−1 | immediate, register, `qword [mem]` |

## Result
- The digits (1 to 20, no sign, no padding) are appended.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_udec.asm - numbers as unsigned and as signed
%include "buf.inc"

section .bss
b:      resb NkBuf_size

section .text
global _start
_start:
    buf_udec b, 0
    buf_byte b, ' '
    buf_udec b, 1234567
    buf_byte b, ' '
    buf_udec b, -1                  ; all bits set: 2^64 - 1 unsigned
    buf_byte b, 10
    buf_sdec b, -1                  ; the same bits, signed
    buf_byte b, 10
    buf_write b, STDOUT
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_udec
0 1234567 18446744073709551615
-1
```

## Notes
- For widths, padding or other bases use [[buf_print]] (`%8u`, `%x`).

## Under the hood
[[nk_buf_udec]] builds the digits backwards in a small stack buffer and appends them with [[nk_buf_add]].

## See also
- [[buf_sdec]], [[buf_hex]], [[buf_print]], [[print_udec]], [[buf.inc]]
