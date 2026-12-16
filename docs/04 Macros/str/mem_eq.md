---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# mem_eq

Compare two blocks of memory of the same length: `rax` = 1 if all bytes are equal, 0 if not.

## Syntax
```nasm
mem_eq A, B, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A`, `B` | addresses of the two blocks | label, register |
| `N` | number of bytes to compare | register, immediate, `qword [mem]` |

## Result
- `rax` = 1 if the `N` bytes are equal (also when `N` = 0), else 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; mem_eq.asm - compare blocks that may contain zero bytes
%include "str.inc"
%include "fmt.inc"

section .data
blk1:  db 1, 0, 2, 0, 3
blk2:  db 1, 0, 2, 0, 4

section .text
global _start
_start:
    mem_eq blk1, blk2, 4
    mov rbx, rax
    mem_eq blk1, blk2, 5
    print "first 4 bytes equal: %d, all 5: %d\n", rbx, rax
    sys_exit 0
```
```text
first 4 bytes equal: 1, all 5: 0
```

## Notes
- Unlike [[str_eq]] it does not stop at a zero byte, so it works on binary data and on pointer + length pieces (compare a [[next_token]] result: check the length first, then `mem_eq`).

## Under the hood
[[nk_mem_eq]] compares 16 bytes per step with `movdqu` + `pcmpeqb` + `pmovmskb` (SSE2); the last step re-reads the final 16 bytes, overlapping the previous step, so no byte outside the two blocks is read. Below 16 bytes it compares two overlapping qwords, two dwords, or single bytes. About 20 times faster than `repe cmpsb` ([[CMPS]], [[REP]]) on 1000 bytes. The `xmm` registers are saved and restored.

## See also
- [[str_eq]], [[mem_copy]], [[mem_set]]
- [[str.inc]]
