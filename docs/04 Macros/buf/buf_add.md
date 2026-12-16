---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_add

Append bytes given as pointer + length: a slice of a line, a token, binary data, or another buffer's contents.

## Syntax
```nasm
buf_add B, PTR, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `PTR` | address of the bytes (may point into `B` itself) | label, register, `qword [mem]` |
| `LEN` | number of bytes (0 appends nothing) | immediate, register, `qword [mem]` |

## Result
- The bytes are copied to the end; `[B + NkBuf.len]` grows by `LEN`. `data` may have moved.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_add.asm - pick words out of a line, and double a buffer
%include "buf.inc"
%include "str.inc"

cstr text, "alpha beta gamma"

section .bss
b:      resb NkBuf_size
cursor: resq 1

section .text
global _start
_start:
    lea rax, [text]
    mov [cursor], rax
.word:
    next_token cursor, " "          ; rax = word, rdx = its length
    test rax, rax
    jz .done
    buf_add b, rax, rdx             ; pointer + length: no NUL needed
    buf_add b, "|", 1
    jmp .word
.done:
    buf_add b, [b + NkBuf.data], [b + NkBuf.len]   ; append itself
    buf_byte b, 10
    buf_write b, STDOUT
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_add
alpha|beta|gamma|alpha|beta|gamma|
```

## Notes
- `PTR` may point into the buffer itself (`buf_add b, [b + NkBuf.data], [b + NkBuf.len]` doubles it): the routine notices and copies from the new place if the buffer moves while growing.
- A string literal works as `PTR` (`buf_add b, "|", 1`), but you must give its length; [[buf_str]] measures it for you.
- Out of memory stops the program with `nasmkit: out of memory (buf)` (exit status 1).

## Under the hood
[[nk_buf_add]] calls [[nk_buf_reserve]] for `LEN` bytes, then [[nk_mem_copy]].

## See also
- [[buf_str]], [[buf_byte]], [[buf_print]], [[buf.inc]]
