---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_free

Release a buffer's memory. The buffer is empty afterwards and can be used again.

## Syntax
```nasm
buf_free B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- The memory is back on the heap; `data`, `len` and `cap` are 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_free.asm - free a buffer, then use it again
%include "buf.inc"

section .bss
b:      resb NkBuf_size

section .text
global _start
_start:
    buf_str b, "first life"
    print "%S\n", qword [b + NkBuf.data], qword [b + NkBuf.len]
    buf_free b
    print "freed: len %d cap %d data %p\n", qword [b + NkBuf.len], \
          qword [b + NkBuf.cap], qword [b + NkBuf.data]
    buf_str b, "second life"        ; an empty buffer works as before
    print "%S\n", qword [b + NkBuf.data], qword [b + NkBuf.len]
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_free
first life
freed: len 0 cap 0 data 0x0
second life
```

## Notes
- Freeing an empty buffer (data 0) does nothing, so freeing twice is harmless.
- Any pointer into the old data (from [[buf_cstr]], [[buf_reserve]] or `[B + NkBuf.data]`) is invalid afterwards.
- To empty a buffer that you will fill again, [[buf_clear]] is cheaper: it keeps the memory.

## Under the hood
[[nk_buf_free]] calls [[nk_mem_free]] on `data` and zeroes the fields.

## See also
- [[buf_init]], [[buf_clear]], [[buf.inc]]
