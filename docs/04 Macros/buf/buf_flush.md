---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_flush

Write a buffer's contents to a file descriptor, then empty it: the usual step in a loop that produces a lot of output.

## Syntax
```nasm
buf_flush B, FD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `FD` | file descriptor | immediate, register, `qword [mem]` |

## Result
- `rax` = 0 or `-errno`, as for [[buf_write]]. `[B + NkBuf.len]` = 0 afterwards, also after an error.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_flush.asm - 100000 lines, written in 64 KiB pieces
%include "buf.inc"

section .bss
out:    resb NkBuf_size

section .text
global _start
_start:
    xor ebx, ebx                    ; line number
    xor r12d, r12d                  ; how many writes
.line:
    inc rbx
    buf_print out, "%d\n", rbx
    cmp qword [out + NkBuf.len], 65536
    jb .more
    buf_flush out, STDOUT           ; big enough: out it goes
    or_die "write"
    inc r12
.more:
    cmp rbx, 100000
    jb .line
    buf_flush out, STDOUT           ; the rest
    inc r12
    eprint "%d write calls\n", r12
    buf_free out
    sys_exit 0
```
```text
$ ./build/buf_flush | tail -2
99999
100000
9 write calls
```

## Notes
- Flushing at a size (here 64 KiB) keeps memory small and the number of system calls low: 100000 lines took 9 writes instead of 100000.
- Flush before the program ends: whatever is still in a buffer when you call [[sys_exit]] is lost.
- The buffer is emptied even when the write fails, so a loop does not grow without limit; check `rax` if the error matters.

## Under the hood
[[nk_buf_flush]] calls [[nk_buf_write]] and sets `len` to 0.

## See also
- [[buf_write]], [[buf_clear]], [[buf.inc]]
