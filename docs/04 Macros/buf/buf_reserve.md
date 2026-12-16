---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_reserve

Make room for a number of bytes at the end of a buffer and get their address, for code that writes there directly (a `read`, a copy, a conversion); [[buf_commit]] then counts them.

## Syntax
```nasm
buf_reserve B, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `N` | bytes of room needed | immediate, register, `qword [mem]` |

## Result
- `rax` = `data + len`: the first free byte. At least `N` bytes from there may be written.
- `[B + NkBuf.len]` is unchanged: nothing is counted until [[buf_commit]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_reserve.asm - read all of stdin into one buffer
%include "buf.inc"

section .bss
in:     resb NkBuf_size

section .text
global _start
_start:
.read:
    buf_reserve in, 65536           ; room for the next read
    sys_read STDIN, rax, 65536      ; straight into the buffer
    or_die "read"
    test rax, rax
    jz .eof                         ; 0: end of input
    buf_commit in, rax              ; count what arrived
    jmp .read
.eof:
    print "%d bytes, cap %d:\n", qword [in + NkBuf.len], qword [in + NkBuf.cap]
    buf_write in, STDOUT
    buf_free in
    sys_exit 0
```
```text
$ printf 'one\ntwo\nthree\n' | ./build/buf_reserve
14 bytes, cap 69616:
one
two
three
```

## Notes
- The address is valid until the next call that can grow the buffer (any append, `buf_reserve`, [[buf_cstr]]). Write first, commit, then append.
- You may commit fewer bytes than you reserved (a short `read`), or none.
- Reserving in a loop costs nothing when there is room already; when there is not, the buffer doubles, so reading a big input takes a few dozen copies, not one per read.

## Under the hood
[[nk_buf_reserve]] checks `len + N` against `cap` and, if needed, grows the block with [[nk_mem_realloc]] to the larger of double the capacity, `len + N` and 64 bytes.

## See also
- [[buf_commit]], [[buf_add]], [[sys_read]], [[buf.inc]]
