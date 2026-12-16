---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_init

Make an empty growable array (a vector) whose items are a given number of bytes. No memory is allocated until the first item is added.

## Syntax
```nasm
vec_init V, ESIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | address of a 32-byte `Vec` (a `resb Vec_size` in `.bss`, a local, or a heap block) | label, register |
| `ESIZE` | size of one item in bytes: 8 for numbers and pointers, `Point_size` for a struct | immediate, `equ` constant, register |

## Result
- `[V + Vec.data]` = 0, `[V + Vec.len]` = 0, `[V + Vec.cap]` = 0, `[V + Vec.esize]` = `ESIZE`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; vec_init.asm - a vector of 8-byte numbers
%include "vec.inc"
%include "fmt.inc"

section .bss
nums:   resb Vec_size               ; the 32-byte Vec header

section .text
global _start
_start:
    vec_init nums, 8                ; empty, items of 8 bytes
    print "len %d cap %d esize %d data %p\n", qword [nums + Vec.len], \
          qword [nums + Vec.cap], qword [nums + Vec.esize], qword [nums + Vec.data]
    vec_push nums, 42
    print "len %d cap %d\n", qword [nums + Vec.len], qword [nums + Vec.cap]
    vec_free nums
    sys_exit 0
```
```text
$ ./build/vec_init
len 0 cap 0 esize 8 data 0x0
len 1 cap 8
```

## Notes
- A `Vec` is just 4 qwords: `.data` (pointer to item 0), `.len` (items in use), `.cap` (items that fit before the next grow), `.esize`. Read them directly: `mov rcx, [v + Vec.len]`.
- Initialise every `Vec` before using it: [[vec_push]] on uninitialised (non-zero) memory follows a garbage pointer. A `Vec` in `.bss` starts all-zero, which is the same as `vec_init V, 0`, so the item size still has to be set.
- Calling `vec_init` on a vector that holds memory leaks it: call [[vec_free]] first.
- The first add allocates room for 8 items; after that the capacity doubles each time it is full.

## Under the hood
[[nk_vec_init]] stores the four fields.

## See also
- [[vec_push]], [[vec_add]], [[vec_free]], [[vec.inc]]
