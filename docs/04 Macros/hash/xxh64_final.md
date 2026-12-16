---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# xxh64_final

The xxHash64 of everything added to a streaming state so far: `rax` = the hash. The state is not changed, so more [[xxh64_update]] calls may follow (a running hash).

## Syntax
```nasm
xxh64_final STATE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STATE` | address of the state | label, register, `qword [mem]` |

## Result
- `rax` = the hash of all bytes added since [[xxh64_init]], equal to [[xxh64]] of them with the same seed.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, the `xmm` registers

## Example
```nasm
; xxh64_final.asm - a running hash: the result after every line so far
%include "hash.inc"
%include "fmt.inc"

cstr l1, "alpha", 10
cstr l2, "beta", 10
cstr l3, "gamma", 10

section .bss
st: resb Xxh64_size

section .text
global _start
_start:
    xxh64_init st, 0
    xxh64_update st, l1, l1_len
    xxh64_final st                      ; does not end the stream
    print "after 1 line:  %016x\n", rax
    xxh64_update st, l2, l2_len
    xxh64_final st
    print "after 2 lines: %016x\n", rax
    xxh64_update st, l3, l3_len
    xxh64_final st
    print "after 3 lines: %016x\n", rax
    sys_exit 0
```
```text
after 1 line:  e56631e04077c052
after 2 lines: 9a88e1d707526c74
after 3 lines: 7734d22aed3e2fb1
```

## Notes
- Unlike [[sha256_final]], this does not use the state up: call it as often as you like.
- With fewer than 32 bytes in total the lanes are never used; the hash then starts from `seed + P5`, exactly as the specification says.

## Under the hood
[[nk_xxh64_final]] folds the four lanes into one value (rotations and four merge rounds), adds the total length, mixes in the waiting bytes (8, 4, then 1 at a time) and finishes with the avalanche (shifts, xors and two multiplies). It works on copies in registers, which is why the state stays as it was.

## See also
- [[xxh64_init]], [[xxh64_update]], [[xxh64]]
- [[hash.inc]]
