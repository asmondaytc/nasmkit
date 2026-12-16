---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_cstr

Put a NUL after the buffer's text so it can be used as a C string (for [[sys_open]], [[str_find]], `%s`), without counting the NUL in the length.

## Syntax
```nasm
buf_cstr B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- `rax` = `[B + NkBuf.data]`, a NUL-terminated string. `[B + NkBuf.len]` is unchanged.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_cstr.asm - build a path, then use it as a C string
%include "buf.inc"
%include "str.inc"

section .bss
path:   resb NkBuf_size

section .text
global _start
_start:
    buf_str path, "/tmp/report-"
    buf_udec path, 2026
    buf_str path, ".txt"
    buf_cstr path                   ; rax = "/tmp/report-2026.txt"
    mov rbx, rax
    strlen rbx
    print "%s (len %d, NkBuf.len %d)\n", rbx, rax, qword [path + NkBuf.len]
    str_ends rbx, ".txt"
    print "ends with .txt: %d\n", rax
    buf_str path, ".bak"            ; appending overwrites the NUL
    buf_cstr path
    print "%s\n", rax
    buf_free path
    sys_exit 0
```
```text
$ ./build/buf_cstr
/tmp/report-2026.txt (len 20, NkBuf.len 20)
ends with .txt: 1
/tmp/report-2026.txt.bak
```

## Notes
- The NUL sits just after the text, in the buffer's spare room; the next append overwrites it. Call `buf_cstr` again after appending.
- It may grow the buffer by one byte, so `data` can move: use the returned `rax`, not an older pointer.

## Under the hood
[[nk_buf_cstr]] reserves one byte with [[nk_buf_reserve]], stores 0 there and returns `data`.

## See also
- [[buf_str]], [[buf_write]], [[buf.inc]]
