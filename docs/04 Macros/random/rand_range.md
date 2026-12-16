---
tags: [macro, layer/random]
layer: "[[random.inc]]"
---
# rand_range

Return a random integer from 0 to `N - 1` in `rax`, every value equally likely.

## Syntax
```nasm
rand_range N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `N` | how many different values (the result is below `N`) | register, immediate, `qword [mem]` |

## Result
- `rax` = uniform random value in `0 … N-1` (unsigned).
- `N` = 0 gives 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
A die roll is `rand_range 6` plus 1 (from [[rand_seed]]):
```nasm
    rand_range 6
    inc rax                     ; 1..6
    print "%d ", rax
```
```text
1 5 1 1 5 2 3 2 4 1 
```

## Notes
- **No modulo bias.** The obvious `rand` then `div` by `N` favours small remainders whenever `N` does not divide 2⁶⁴. This macro uses Lemire's method: multiply the 64-bit random value by `N` (a 128-bit product), take the high half as the result, and draw again in the rare case the low half falls in the small region that would make some results more likely. The test suite rolls 600 000 dice and checks every face comes up close to 100 000 times.
- For a range `LO … HI`: `rand_range HI - LO + 1` then add `LO` (compute the count into a register first if it is not a constant).
- To shuffle an array, Fisher–Yates: for `i` from the last index down to 1, put `i + 1` in a register, `rand_range` it to get `j` (0 … i), and swap elements `i` and `j`. (Macro arguments cannot be expressions with registers: compute `i + 1` first.)

## Under the hood
```nasm
    call nk_rand
    mul rbx                 ; rdx:rax = random * N
    cmp rax, rbx            ; low half >= N: never biased
    jae .done
    ...                     ; else compare with (2^64 - N) mod N, maybe draw again
.done:
    mov rax, rdx            ; the high half is the result
```

## See also
- [[rand]], [[rand_seed]], [[rand_double]]
