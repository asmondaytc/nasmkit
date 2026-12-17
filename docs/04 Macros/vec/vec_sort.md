---
tags: [macro, layer/vec]
layer: "[[vec.inc]]"
---
# vec_sort

Sort the items of a vector with your own comparison. The sort is **stable**: items that compare equal keep their order, so you can sort by one key and then by another.

## Syntax
```nasm
vec_sort V, CMP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `V` | the vector | label, register, `qword [mem]` |
| `CMP` | a function `cmp(a, b)` that gets the **addresses** of two items and returns `rax` < 0 if a comes first, 0 if they are equal, > 0 if b comes first | label of a [[proc]] or [[cfunc]], or a C function such as one you would give `qsort` |

## Result
- The items are in order in `[V + Vec.data]`; `[V + Vec.len]` is unchanged. No value is returned in a register.
- Out of memory (it needs 16 bytes of scratch memory per item, kept for the next sort) stops the program with a message, like [[vec_add]]. [[vec_sort_unstable]] needs none.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp
- `CMP` is called with the stack 16-byte aligned and must follow the C convention (keep rbx, rbp, r12–r15); a [[proc]] does.

## Example
```nasm
; vs.asm - vec_sort: sort words by length, keeping the input order for ties
%include "fmt.inc"
%include "vec.inc"

section .rodata
cstr w1, "pear"
cstr w2, "fig"
cstr w3, "banana"
cstr w4, "kiwi"
cstr w5, "apple"
cstr w6, "date"

section .bss
words: resb Vec_size

section .text
global _start

; by_length(a, b): a and b are ADDRESSES of items, here of string pointers
proc by_length, a, b
    uses rbx
    mov rax, [a]
    strlen qword [rax]
    mov rbx, rax
    mov rax, [b]
    strlen qword [rax]
    sub rbx, rax                        ; < 0, 0 or > 0
    mov rax, rbx
endproc

_start:
    vec_init words, 8
    vec_push words, w1
    vec_push words, w2
    vec_push words, w3
    vec_push words, w4
    vec_push words, w5
    vec_push words, w6
    vec_sort words, by_length
    xor ebx, ebx
    .while rbx < qword [words + Vec.len]
        vec_at words, rbx
        print "%s\n", qword [rax]
        inc rbx
    .endw
    sys_exit 0
```
```text
fig
pear
kiwi
date
apple
banana
```
`pear`, `kiwi` and `date` all have 4 letters and stay in the order they were added.

## Notes
- **The items are not the values themselves:** `CMP` gets pointers to them. For a vector of 8-byte numbers, `mov rax, [a]` then `mov rax, [rax]` loads the number; for a vector of string pointers (as above) the same two loads give the string's address; for a vector of structs, `[a]` points at the struct.
- **Write the comparison without overflow:** `sub` of two keys is fine for small numbers, but for any 64-bit values compare them (`.if rax < rcx` ... `return -1`), because `a - b` can overflow and give the wrong sign.
- **How:** it sorts an array of pointers to the items (8 bytes each, so big items are not copied over and over): insertion sort on runs of 16, then merging the runs, always taking the left item when two are equal (that is what makes it stable). Then it puts the items themselves in that order in one pass, following the permutation's cycles, so each item moves about once. Its scratch memory (16 bytes per item) is kept for the next sort, so sorting the same vector again touches no new memory; a sort started from inside a comparison gets its own scratch block.
- **Speed:** 40,000 items of 104 bytes sort in about 4.5 ms on a Ryzen 5 5600X, as fast as C's `qsort`, which also calls a comparison through a pointer; C++'s `std::sort` and `std::stable_sort` are faster because the compiler builds the comparison into the loop. For numbers and pointers, [[vec_sort_unstable]] is about 20 % faster still (slightly faster than glibc's `qsort`), and needs no memory.
- `make test` checks it against Python's `sorted` (also stable): up to 100,000 items, many equal keys, item sizes 16 to 104 bytes with every byte checked.

## Under the hood
```nasm
    ; rdi = V, rsi = CMP
    call nk_vec_sort                    ; lib/sort.asm
```

## See also
- [[vec_sort_unstable]], [[vec.inc]], [[vec_at]], [[proc]]
- [[Application - dupes]]: sorts files by size, then by hash
