---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_size

Append a size in bytes as text for people (`4.5 KiB`, `2.9 MiB`) to a growable buffer: the text of [[fmt_size]].

## Syntax
```nasm
buf_size B, BYTES
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `BYTES` | the size, 0 to 2⁶⁴−1 (unsigned) | register, immediate, `qword [mem]` |

## Result
- The text is appended: `1023 B` below 1024 bytes, else one decimal and a binary unit (`1.0 KiB`, `293.0 KiB`, `1.2 MiB` … `16.0 EiB`), rounded to the nearest; the exact rule is in [[fmt_size#Result]]. No NUL is counted (use [[buf_cstr]] for a C string).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_size.asm - a line about each file named on the command line
%include "buf.inc"
%include "args.inc"

section .bss
out:    resb NkBuf_size
st:     resb Stat_size

section .text
global _start
_start:
    args_init
    mov ebx, 1
.next:
    arg rbx
    test rax, rax
    jz .done
    mov r12, rax
    sys_stat r12, st
    .if rax == 0
        buf_str  out, r12
        buf_str  out, ": "
        buf_size out, qword [st + Stat.st_size]
        buf_byte out, 10
    .endif
    inc rbx
    jmp .next
.done:
    buf_write out, STDOUT
    sys_exit 0
```
```text
$ ./build/buf_size report.txt photos/big.jpg /nonexistent
report.txt: 4.5 KiB
photos/big.jpg: 2.9 MiB
```
(`report.txt` has 4600 bytes, `photos/big.jpg` 3,000,000; `/nonexistent` cannot be read and is left out.)

## Notes
- The whole report is built in the buffer and written with one [[buf_write]], as for every `buf` macro.
- Out of memory stops the program, as for every append ([[buf.inc#Rules]]).

## Under the hood
[[nk_buf_size]] reserves 16 bytes with [[nk_buf_reserve]], writes the text there with [[nk_fmt_size]] and counts its length with [[nk_buf_commit]].

## See also
- [[fmt_size]]: the same into a fixed buffer, and the exact rule
- [[buf_udec]], [[buf_print]], [[buf.inc]]
