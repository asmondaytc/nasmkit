---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# mem_set

Fill a block of memory with one byte value (C's `memset`). `rax` = the block.

## Syntax
```nasm
mem_set DST, BYTE, N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DST` | address of the block (writable) | label, register |
| `BYTE` | the fill value; only the low 8 bits are used | immediate (`0`, `' '`, `'#'`), register |
| `N` | number of bytes; 0 writes nothing | register, immediate, `qword [mem]` |

## Result
- `N` bytes at `DST` are set to `BYTE`; `rax` = `DST`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; mem_set.asm - fill a buffer, then draw a bar
%include "str.inc"
%include "fmt.inc"

section .bss
bar:    resb 41

section .text
global _start
_start:
    mem_set bar, '-', 40
    mov byte [bar + 40], 0
    mem_set bar, '#', 15        ; 15 of 40 done
    print "[%s] %d%%\n", bar, 37
    sys_exit 0
```
```text
[###############-------------------------] 37%
```

## Notes
- `mem_set` does not add a terminating zero. Write it yourself if the block is to be printed as a string, as above.
- Memory in `.bss` and from [[alloc_pages]] / [[sys_mmap]] is already zero; clearing it again is not needed.

## Under the hood
[[nk_mem_set]] is `rep stosb` ([[STOS]]).

## See also
- [[mem_copy]], [[mem_eq]]
- [[str.inc]]
