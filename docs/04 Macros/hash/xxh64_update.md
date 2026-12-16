---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# xxh64_update

Add bytes to a streaming xxHash64 started with [[xxh64_init]]. Pieces of any size, in any number: the result is always the same as [[xxh64]] of everything at once.

## Syntax
```nasm
xxh64_update STATE, BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STATE` | address of the state | label, register, `qword [mem]` |
| `BUF` | address of the bytes to add | label, register, `qword [mem]` |
| `LEN` | how many (0 does nothing) | immediate, register, `qword [mem]` |

## Result
- No result; `STATE` is updated.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, the `xmm` registers

## Example
```nasm
; xxh64_update.asm - feed 100 bytes in pieces of 1, 7 and 33 bytes
%include "hash.inc"
%include "fmt.inc"

section .bss
data:  resb 100
state: resb Xxh64_size

section .text
global _start
_start:
    xor ecx, ecx                        ; data[i] = i
.fill:
    mov [data + rcx], cl
    inc ecx
    cmp ecx, 100
    jb .fill
    xxh64 data, 100, 0
    print "one shot: %016x\n", rax

    lea r12, [rel piece_sizes]          ; r12 = next piece size
    mov r13, data                       ; r13 = next byte
.size:
    mov rbx, [r12]
    test rbx, rbx
    jz .sizes_done
    xxh64_init state, 0
    lea r14, [data + 100]               ; end
    mov r13, data
.piece:
    mov r15, r14
    sub r15, r13                        ; bytes left
    .if r15 > rbx
        mov r15, rbx
    .endif
    xxh64_update state, r13, r15
    add r13, r15
    cmp r13, r14
    jb .piece
    xxh64_final state
    print "pieces of %2d: %016x\n", rbx, rax
    add r12, 8
    jmp .size
.sizes_done:
    sys_exit 0

section .rodata
piece_sizes: dq 1, 7, 33, 0
```
```text
one shot: 6ac1e58032166597
pieces of  1: 6ac1e58032166597
pieces of  7: 6ac1e58032166597
pieces of 33: 6ac1e58032166597
```

## Notes
- Pieces smaller than 32 bytes are collected in the state until a 32-byte stripe is complete, so tiny updates are correct but slower than big ones. For speed, give it 4 KiB or more at a time (the file routines use 64 KiB).
- `tests/checks/hash.sh` feeds thousands of messages in random pieces (including empty ones) and compares with the one-shot result and with a Python model.

## Under the hood
[[nk_xxh64_update]] first completes a waiting partial stripe, then runs whole stripes straight from `BUF` (the same loop as [[xxh64]]), and keeps the last `LEN mod 32` bytes in the state (copied with `rep movsb`).

## See also
- [[xxh64_init]], [[xxh64_final]], [[xxh64]]
- [[hash.inc]]
