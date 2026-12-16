---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# xxh64_init

Start a streaming xxHash64: data can then be added in pieces with [[xxh64_update]], and [[xxh64_final]] gives the same hash as [[xxh64]] of all the bytes at once.

## Syntax
```nasm
xxh64_init STATE, SEED
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STATE` | address of `Xxh64_size` bytes (`resb Xxh64_size`), any alignment | label, register, `qword [mem]` |
| `SEED` | the seed, as for [[xxh64]] | immediate, register, `qword [mem]` |

## Result
- No result. `STATE` holds the seed, the four lanes, the byte count and up to 31 waiting bytes.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, the `xmm` registers

## Example
```nasm
; xxh64_init.asm - two streaming hashes with different seeds side by side
%include "hash.inc"
%include "fmt.inc"

cstr part1, "first half, "
cstr part2, "second half"
cstr whole, "first half, second half"

section .bss
a: resb Xxh64_size
b: resb Xxh64_size

section .text
global _start
_start:
    xxh64_init a, 0
    xxh64_init b, 42
    xxh64_update a, part1, part1_len
    xxh64_update b, part1, part1_len
    xxh64_update a, part2, part2_len
    xxh64_update b, part2, part2_len
    xxh64_final a
    mov rbx, rax
    xxh64_final b
    print "seed 0:  %016x\nseed 42: %016x\n", rbx, rax
    xxh64 whole, whole_len, 0           ; one shot, same bytes
    print "one shot, seed 0: %016x\n", rax
    sys_exit 0
```
```text
seed 0:  f059a387ecd62c7c
seed 42: b93161d035447abb
one shot, seed 0: f059a387ecd62c7c
```

## Notes
- Init a state again to start a new hash; there is nothing to free.
- Each state is independent: several files or messages can be hashed side by side.
- The state is plain memory (`struc Xxh64` in [[hash.inc]]): it may live in `.bss`, on the stack or in a [[mem_alloc]] block, and can be copied to fork a hash.

## Under the hood
[[nk_xxh64_init]] stores the seed, zeroes the counters and sets the lanes to `seed + P1 + P2`, `seed + P2`, `seed`, `seed - P1`.

## See also
- [[xxh64_update]], [[xxh64_final]], [[xxh64]]
- [[hash.inc]]
