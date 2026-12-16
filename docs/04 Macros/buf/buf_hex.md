---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_hex

Append a number in hexadecimal with a `0x` prefix, at least a given number of digits, like [[print_hex]].

## Syntax
```nasm
buf_hex B, N [, W]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `N` | the value | immediate, register, `qword [mem]` |
| `W` | minimum number of digits, padded with zeros (optional, default 1; more than 16 counts as 16) | immediate, register |

## Result
- `0x` and the lower-case hex digits are appended.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_hex.asm - addresses and flags in hex
%include "buf.inc"

section .bss
b:      resb NkBuf_size

section .text
global _start
_start:
    buf_hex b, 255
    buf_byte b, ' '
    buf_hex b, 255, 8
    buf_byte b, ' '
    mov rax, 0xdeadbeefcafe
    buf_hex b, rax, 4               ; more digits than W: all are kept
    buf_byte b, 10
    buf_write b, STDOUT
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_hex
0xff 0x000000ff 0xdeadbeefcafe
```

## Notes
- Without the `0x`, or in upper case, use [[buf_print]] with `%x`, `%08X`.

## Under the hood
[[nk_buf_hex]] builds the digits backwards (4 bits at a time) and appends them with [[nk_buf_add]].

## See also
- [[buf_udec]], [[buf_print]], [[print_hex]], [[buf.inc]]
