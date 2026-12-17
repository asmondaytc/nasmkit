---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_sort_unstable

Sort the items of a vector in place, without any extra memory. Faster than [[vec_sort]] for small items such as numbers and pointers, but **not stable**: items that compare equal may end up in any order.

## Syntax
```nasm
vec_sort_unstable V, CMP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | the vector | label, register, `qword [mem]` |
| `CMP` | a function `cmp(a, b)` that gets the **addresses** of two items and returns `rax` < 0 if a comes first, 0 if they are equal, > 0 if b comes first | label of a [[proc]] or [[cfunc]], or a C function |

## Result
- The items are in order in `[V + Vec.data]`. No value is returned in a register.
- It never allocates memory, so it cannot run out of memory and needs no [[heap.inc]] block.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp
- `CMP` is called with the stack 16-byte aligned and must follow the C convention.

## Example
```nasm
; top.asm - vec_sort_unstable: the ten largest of a million numbers
%include "fmt.inc"
%include "vec.inc"
%include "random.inc"

section .bss
nums: resb Vec_size

section .text
global _start

; descending(a, b): a and b are ADDRESSES of 8-byte numbers
proc descending, a, b
    mov rax, [a]
    mov rcx, [b]
    mov rax, [rax]
    mov rcx, [rcx]
    .if rax > rcx
        return -1                       ; the bigger one first
    .elseif rax < rcx
        return 1
    .endif
    return 0
endproc

_start:
    rand_seed 2026
    vec_init nums, 8
    xor ebx, ebx
    .while rbx < 1000000
        rand_range 1000000000
        vec_push nums, rax
        inc rbx
    .endw
    vec_sort_unstable nums, descending  ; in place: no extra memory
    xor ebx, ebx
    .while rbx < 10
        vec_at nums, rbx
        print "%d\n", qword [rax]
        inc rbx
    .endw
    sys_exit 0
```
```text
999999992
999999273
999999067
999998030
999997012
999994158
999994002
999993309
999993191
999993062
```

## Notes
- **Which sort?** Use [[vec_sort]] (stable) unless you know equal items may be reordered. `vec_sort_unstable` is the choice for numbers and pointers (about 20 % faster than [[vec_sort]] on 8-byte items, and slightly faster than glibc's `qsort`), when memory is tight, or inside a program that must not allocate.
- **How:** an introsort, the algorithm of C's `qsort` and C++'s `std::sort`: quicksort with the median of three items as pivot and Hoare partitioning (so many equal keys still split evenly), insertion sort for ranges of up to 16 items, and heapsort for a range that goes more than 2·log₂ n levels deep, so even a hostile input takes O(n log n). The ranges still to do are kept on a small stack inside the routine (at most 64), not by recursion.
- **Big items are swapped byte for byte** (8 at a time): for items much larger than 16 bytes, [[vec_sort]], which sorts pointers and moves each item about once, is as fast or faster.
- `make test` checks both sorts against Python: up to 100,000 items, all keys equal, sorted and reversed input, item sizes 16 to 104 bytes with every byte checked, and the heapsort path forced on (the test hook `nk_sort_max_depth`).

## Under the hood
```nasm
    ; rdi = V, rsi = CMP
    call nk_vec_sort_unstable           ; lib/sort.asm
```

## See also
- [[vec_sort]], [[vec.inc]], [[proc]]
