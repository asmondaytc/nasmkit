---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# mem_copy

Copy a block of bytes from one place to another; the blocks may overlap (C's `memmove`). `rax` = the destination.

## Syntax
```nasm
mem_copy DST, SRC, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DST` | address to copy to (writable) | label, register |
| `SRC` | address to copy from | label, register |
| `N` | number of bytes; 0 copies nothing | register, immediate, `qword [mem]` |

## Result
- `N` bytes from `SRC` are at `DST`, exactly as `SRC` was before the call, even if the blocks overlap.
- `rax` = `DST`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Opening a gap in a string by moving its tail two bytes to the right, an overlapping copy:

```nasm
; mem_copy.asm - insert by shifting bytes right (overlapping copy)
%include "str.inc"
%include "fmt.inc"

section .data
buf:    db "abcdef", 0, 0, 0, 0

section .text
global _start
_start:
    lea rsi, [buf + 2]          ; "cdef" plus its NUL: 5 bytes
    lea rdi, [buf + 4]          ; move them 2 to the right (overlap)
    mem_copy rdi, rsi, 5
    mov word [buf + 2], "XY"    ; fill the gap
    print "%s\n", buf
    sys_exit 0
```
```text
abXYcdef
```

## Notes
- Copies any bytes, zeros included; for strings that end at a zero use [[str_copy]].
- Overlap is handled by copying backwards when `DST` is inside `SRC`'s block. The direction flag is set for that and cleared again before returning.
- It uses `rep movsb`, which is fast on current CPUs for both small and large blocks ([[MOVS]], [[REP]]).

## Under the hood
[[nk_mem_copy]] compares the addresses and runs `rep movsb` forwards or (with `std`) backwards.

## See also
- [[mem_set]], [[mem_eq]], [[str_copy]]
- [[str.inc]]
