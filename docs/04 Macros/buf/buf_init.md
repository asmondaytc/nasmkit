---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_init

Make an empty growable byte buffer, optionally with room for a number of bytes reserved at once.

## Syntax
```nasm
buf_init B [, CAP]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `CAP` | bytes to reserve now (optional, default 0: nothing is allocated until the first append) | immediate, register, `qword [mem]` |

## Result
- `[B + NkBuf.len]` = 0. With `CAP` > 0, `[B + NkBuf.cap]` >= `CAP` and `[B + NkBuf.data]` points to the memory; otherwise both are 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_init.asm - an empty buffer, and one with room reserved
%include "buf.inc"

section .bss
a:      resb NkBuf_size
b:      resb NkBuf_size

section .text
global _start
_start:
    buf_init a                      ; empty: no memory yet
    print "a: len %d cap %d data %p\n", qword [a + NkBuf.len], \
          qword [a + NkBuf.cap], qword [a + NkBuf.data]
    buf_init b, 1000                ; room for 1000 bytes now
    print "b: len %d cap %d\n", qword [b + NkBuf.len], qword [b + NkBuf.cap]
    buf_str a, "grows by itself"
    print "a: len %d cap %d\n", qword [a + NkBuf.len], qword [a + NkBuf.cap]
    buf_free a
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_init
a: len 0 cap 0 data 0x0
b: len 0 cap 1024
a: len 15 cap 64
```

## Notes
- An `NkBuf` is three qwords: `.data` (the bytes), `.len` (how many are used), `.cap` (how many fit before the buffer must grow). Read them directly.
- A buffer in `.bss` starts all zero, which is already an empty buffer: `buf_init` is only needed for memory that is not zero (a [[local]], a heap block) or to reserve room.
- Reserving is only an optimisation: appending grows the buffer anyway (doubling, at least 64 bytes). Reserve when you know the size, to save the copies.
- `buf_init` on a buffer that holds memory leaks it: call [[buf_free]] first.
- The capacity can be a little more than asked for: the heap hands out blocks in size classes.

## Under the hood
[[nk_buf_init]] clears the three fields and, for `CAP` > 0, calls [[nk_buf_reserve]].

## See also
- [[buf_free]], [[buf_clear]], [[buf_reserve]], [[buf.inc]]
