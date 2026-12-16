---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_at

Get the address of item `I` of a vector, with a bounds check.

## Syntax
```nasm
vec_at V, I
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | address of a 32-byte `Vec` (a `resb Vec_size` in `.bss`, a local, or a heap block) | label, register |
| `I` | item index, from 0 | register, immediate, `qword [mem]` |

## Result
- `rax` = address of item `I`, or **0** if `I` is not below `[V + Vec.len]`. The comparison is unsigned, so a negative index is out of range too.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; vec_at.asm - bounds-checked access
%include "vec.inc"
%include "proc.inc"
%include "fmt.inc"

section .bss
v:      resb Vec_size

section .text
global _start
_start:
    vec_init v, 8
    vec_push v, 100
    vec_push v, 200
    vec_push v, 300
    mov rbx, -1
.try:
    vec_at v, rbx
    .if rax == 0
        print "item %d: out of range\n", rbx
    .else
        print "item %d: %d\n", rbx, qword [rax]
    .endif
    inc rbx
    cmp rbx, 4
    jle .try
    vec_free v
    sys_exit 0
```
```text
$ ./build/vec_at
item -1: out of range
item 0: 100
item 1: 200
item 2: 300
item 3: out of range
item 4: out of range
```

## Notes
- Read the value with the right size: `mov rcx, [rax]` for 8-byte items, `movzx ecx, byte [rax]` for 1-byte ones.
- The address is valid until the next [[vec_add]] / [[vec_push]].
- Without the check, the address is `[V + Vec.data] + I * esize`: in tight loops over 8-byte items, `mov rcx, [V + Vec.data]` once and use `[rcx + rbx*8]`.

## Under the hood
[[nk_vec_at]]: one unsigned compare with `len`, then `data + i * esize`.

## See also
- [[vec_push]], [[vec_add]], [[vec_remove]], [[vec.inc]]
