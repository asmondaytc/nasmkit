---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_byte

Append one byte: a character, a separator, a newline.

## Syntax
```nasm
buf_byte B, BYTE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `BYTE` | the byte (only the low 8 bits are used) | immediate, `'c'`, register, `qword [mem]` |

## Result
- `[B + NkBuf.len]` grows by 1. `data` may have moved.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_byte.asm - a bar chart, one byte at a time
%include "buf.inc"

section .data
values: dq 3, 7, 5, 1
section .bss
b:      resb NkBuf_size

section .text
global _start
_start:
    xor ebx, ebx
.row:
    buf_udec b, [values + rbx*8]
    buf_byte b, ' '
    mov r12, [values + rbx*8]
.bar:
    buf_byte b, '#'
    dec r12
    jnz .bar
    buf_byte b, 10
    inc rbx
    cmp rbx, 4
    jb .row
    buf_write b, STDOUT
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_byte
3 ###
7 #######
5 #####
1 #
```

## Notes
- Write `'#'` (single quotes): a character constant is a number. `"#"` would be the address of a string.
- For many copies of one byte, [[buf_reserve]] + [[mem_set]] + [[buf_commit]] is faster than a loop.

## Under the hood
[[nk_buf_byte]] reserves one byte with [[nk_buf_reserve]] and stores it.

## See also
- [[buf_add]], [[buf_str]], [[buf.inc]]
