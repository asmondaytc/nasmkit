---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_clear

Empty a vector but keep its memory, to fill it again without reallocating.

## Syntax
```nasm
vec_clear V
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | address of a 32-byte `Vec` (a `resb Vec_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- `[V + Vec.len]` = 0. `.data` and `.cap` are unchanged.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; vec_clear.asm - reuse a vector without giving its memory back
%include "vec.inc"
%include "fmt.inc"

section .bss
v:      resb Vec_size

section .text
global _start
_start:
    vec_init v, 8
    mov rbx, 20
.fill:
    vec_push v, rbx
    dec rbx
    jnz .fill
    print "before: len %d cap %d\n", qword [v + Vec.len], qword [v + Vec.cap]
    vec_clear v
    print "clear:  len %d cap %d\n", qword [v + Vec.len], qword [v + Vec.cap]
    vec_free v
    print "free:   len %d cap %d data %p\n", qword [v + Vec.len], qword [v + Vec.cap], qword [v + Vec.data]
    sys_exit 0
```
```text
$ ./build/vec_clear
before: len 20 cap 32
clear:  len 0 cap 32
free:   len 0 cap 0 data 0x0
```

## Notes
- Use it for a vector reused in a loop (for example, the tokens of each input line). Use [[vec_free]] when the vector is no longer needed.

## Under the hood
[[nk_vec_clear]] stores 0 in `.len`.

## See also
- [[vec_free]], [[vec_pop]], [[vec.inc]]
