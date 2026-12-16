---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_commit

Count bytes that were written directly into the space from [[buf_reserve]].

## Syntax
```nasm
buf_commit B, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `N` | bytes written at the address [[buf_reserve]] returned | immediate, register, `qword [mem]` |

## Result
- `[B + NkBuf.len]` grows by `N`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_commit.asm - sprint straight into the buffer's free space
%include "buf.inc"

section .bss
b:      resb NkBuf_size

section .text
global _start
_start:
    buf_str b, "pi is about "
    buf_reserve b, 32               ; rax = where the next bytes go
    mov rbx, 0x400921FB54442D18     ; 3.14159... as a double
    sprint rax, 32, "%.5f", rbx     ; rax = characters written
    buf_commit b, rax
    buf_byte b, 10
    buf_write b, STDOUT
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_commit
pi is about 3.14159
```

## Notes
- Committing more than the free room (`cap - len`) is a bug: the program stops with `nasmkit: buf_commit: more bytes than buf_reserve made room for` (exit status 1) instead of counting bytes that were never written.
- In the example, [[buf_print]] would do the same in one step; `buf_reserve` + `buf_commit` is for routines that write into memory you give them (`read`, [[sprint]], [[hex_encode]], your own).

## Under the hood
[[nk_buf_commit]] checks `N <= cap - len` and adds `N` to `len`.

## See also
- [[buf_reserve]], [[buf.inc]]
