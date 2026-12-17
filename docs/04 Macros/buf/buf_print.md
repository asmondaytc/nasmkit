---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_print

Append formatted text: the same format string and arguments as [[print]], but the result goes onto the end of a buffer that grows as needed.

## Syntax
```nasm
buf_print B, FMT [, arg ...]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `FMT` | format string: `%d %u %x %s %S %c %f %e %p` ..., flags, width and precision as in [[print]] | string literal, label |
| `arg` | up to 10 values, one per conversion (`%S` takes two: pointer, length) | register, immediate, label, `qword [mem]` |

## Result
- `rax` = number of bytes appended. `data` may have moved.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7 (double formatting), flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_print.asm - a CSV file built in memory, then written at once
%include "buf.inc"

section .data
names:  dq n1, n2, n3
sizes:  dq 4096, 123, 1048576
n1:     db "alpha.txt", 0
n2:     db "b.dat", 0
n3:     db "core", 0
kib:    dq 1024.0

section .bss
csv:    resb NkBuf_size

section .text
global _start
_start:
    buf_print csv, "%s,%s,%s\n", "name", "bytes", "KiB"
    xor ebx, ebx
.row:
    cvtsi2sd xmm0, qword [sizes + rbx*8]
    divsd xmm0, [kib]
    movq rcx, xmm0                  ; doubles go in as their bit pattern
    buf_print csv, "%s,%d,%.2f\n", [names + rbx*8], [sizes + rbx*8], rcx
    inc rbx
    cmp rbx, 3
    jb .row
    buf_print csv, "%-10s|%5d|%x\n", "padded", 42, 255
    print "(the last buf_print appended %d bytes)\n", rax
    buf_write csv, STDOUT
    buf_free csv
    sys_exit 0
```
```text
$ ./build/buf_print
(the last buf_print appended 20 bytes)
name,bytes,KiB
alpha.txt,4096,4.00
b.dat,123,0.12
core,1048576,1024.00
padded    |   42|ff
```

## Notes
- The text is formatted once, straight into the buffer: when it fills up in the middle of a conversion it grows (doubling) and formatting goes on. There is no length limit and nothing is cut.
- Arguments must not point into the same buffer (`%s` of `[B + NkBuf.data]`): growing may move the data while it is being read. Copy it first, or use [[buf_add]], which handles that case.
- Like every macro, `buf_print` clobbers rax, rcx, rdx, rsi, rdi, r8–r11: keep loop counters in rbx, r12–r15 (as `rbx` above).
- The result is not NUL-terminated; [[buf_cstr]] adds the NUL when you need a C string.

## Under the hood
The macro pushes the arguments and calls [[nk_vbprint]] in `lib/fmtbuf.asm`, which runs the formatter of `lib/fmt.asm` of [[print]] and [[sprint]] with a third kind of output: the buffer itself. When it is full the formatter calls [[nk_buf_reserve]], picks up the new address and continues.

## See also
- [[print]] (the conversions), [[sprint]] (a fixed-size buffer), [[buf_write]], [[buf.inc]]
