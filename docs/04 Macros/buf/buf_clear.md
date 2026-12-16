---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_clear

Empty a buffer but keep its memory, to fill it again (one line, one reply, one record at a time).

## Syntax
```nasm
buf_clear B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- `[B + NkBuf.len]` = 0; `data` and `cap` are unchanged.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_clear.asm - one buffer reused for every line
%include "buf.inc"

section .bss
line:   resb NkBuf_size

section .text
global _start
_start:
    mov rbx, 1
.next:
    buf_clear line                  ; empty again, same memory
    mov rax, rbx
    imul rax, rbx
    buf_print line, "%2d squared is %3d\n", rbx, rax
    buf_write line, STDOUT
    inc rbx
    cmp rbx, 4
    jbe .next
    print "one block of %d bytes for all lines\n", qword [line + NkBuf.cap]
    buf_free line
    sys_exit 0
```
```text
$ ./build/buf_clear
 1 squared is   1
 2 squared is   4
 3 squared is   9
 4 squared is  16
one block of 64 bytes for all lines
```

## Notes
- Nothing is freed or overwritten: the old bytes are still in memory until new ones replace them.
- A loop that clears and refills one buffer allocates only while the buffer is still growing to its largest size; after that it never touches the heap.

## Under the hood
[[nk_buf_clear]] stores 0 in `len`.

## See also
- [[buf_flush]] (write, then clear), [[buf_free]], [[buf.inc]]
