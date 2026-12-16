---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_str

Append a NUL-terminated string (without its NUL).

## Syntax
```nasm
buf_str B, CSTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `CSTR` | address of the string, or a "string literal" | label, register, `qword [mem]`, "literal" |

## Result
- `[B + NkBuf.len]` grows by the string's length. `data` may have moved.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_str.asm - join the command-line arguments with ", "
%include "buf.inc"
%include "args.inc"

section .bss
b:      resb NkBuf_size

section .text
global _start
_start:
    args_init
    mov rbx, 1
.each:
    arg rbx
    test rax, rax
    jz .done
    mov r12, rax
    cmp rbx, 1
    je .first
    buf_str b, ", "
.first:
    buf_str b, r12
    inc rbx
    jmp .each
.done:
    buf_str b, `\n`
    buf_write b, STDOUT
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_str red green blue
red, green, blue
```

## Notes
- A "double-quoted" literal is stored as a NUL-terminated string in `.rodata`; escapes such as `\n` need a `backquoted` literal (`` `\n` ``), as in NASM.
- For text that is not NUL-terminated (a token, a line from [[read_line]]) use [[buf_add]] with its length.

## Under the hood
[[nk_buf_str]] measures the string with [[nk_strlen]] and continues in [[nk_buf_add]].

## See also
- [[buf_add]], [[buf_print]], [[buf.inc]]
