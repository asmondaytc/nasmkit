---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_add

Append a new, zero-filled item to a vector and get its address, to fill in a struct.

## Syntax
```nasm
vec_add V
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | address of a 32-byte `Vec` (a `resb Vec_size` in `.bss`, a local, or a heap block) | label, register |

## Result
- `rax` = address of the new last item, all `esize` bytes set to 0. `[V + Vec.len]` grows by 1.
- Out of memory: the program stops with a message (exit status 1).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; vec_add.asm - a vector of structs
%include "vec.inc"
%include "fmt.inc"

struc Point
  .x: resq 1
  .y: resq 1
  .name: resb 8
endstruc

section .bss
pts:    resb Vec_size

section .text
global _start
_start:
    vec_init pts, Point_size        ; 24-byte items
    xor ebx, ebx
.add:
    vec_add pts                     ; rax = new zeroed Point
    mov [rax + Point.x], rbx
    lea rcx, [rbx*3]
    mov [rax + Point.y], rcx
    mov byte [rax + Point.name], 'P'
    lea ecx, [rbx + '0']
    mov [rax + Point.name + 1], cl  ; "P0", "P1"... (rest is already zero)
    inc rbx
    cmp rbx, 4
    jb .add
    xor ebx, ebx
.show:
    vec_at pts, rbx
    lea rcx, [rax + Point.name]
    print "%s = (%d, %d)\n", rcx, qword [rax + Point.x], qword [rax + Point.y]
    inc rbx
    cmp rbx, [pts + Vec.len]
    jb .show
    vec_free pts
    sys_exit 0
```
```text
$ ./build/vec_add
P0 = (0, 0)
P1 = (1, 3)
P2 = (2, 6)
P3 = (3, 9)
```

## Notes
- This is the way to keep **structs** in a vector: define the struct with `struc`, give `Name_size` to [[vec_init]], then `vec_add` and store the fields through `rax`.
- Fill the item **before** the next add: the next add may move the whole array (see [[vec_push]]).
- Because the item starts zeroed, fields you leave alone are 0 and strings stored inside it are terminated by the zeros (the `.name` field in the example).

## Under the hood
[[nk_vec_add]]: grows the array when `len = cap` (doubling, starting at 8 items, through [[mem_realloc]]), clears the new item with [[nk_mem_set]], increments `len`.

## See also
- [[vec_push]], [[vec_at]], [[Recipe - Dynamic Arrays]], [[Structures and Alignment]]
