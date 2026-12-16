---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# xxh64

The 64-bit xxHash (XXH64) of a block of memory: `rax` = the hash. Very fast (about 16 GB/s here), good for spotting equal data and for hash tables, but **not** secure: anyone can make two different inputs with the same value.

## Syntax
```nasm
xxh64 BUF, LEN, SEED
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | address of the bytes | label, register, `qword [mem]` |
| `LEN` | number of bytes (0 is fine) | immediate, register, `qword [mem]` |
| `SEED` | any 64-bit number; 0 is the usual choice. Another seed gives an unrelated hash of the same bytes | immediate, register, `qword [mem]` (an immediate must fit in 32 bits, sign-extended) |

## Result
- `rax` = the hash, the same value every XXH64 implementation gives (`xxhsum`, Python's `xxhash.xxh64`) (the empty input with seed 0 is `0xEF46DB3751D8E999`).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, the `xmm` registers

## Example
```nasm
; xxh64.asm - 64-bit fingerprints of a few strings
%include "hash.inc"
%include "fmt.inc"

cstr s1, "hello world"
cstr s2, "hello worle"                  ; one bit different

section .text
global _start
_start:
    xxh64 s1, s1_len, 0
    print "%016x  %s\n", rax, s1
    xxh64 s2, s2_len, 0
    print "%016x  %s\n", rax, s2
    xxh64 s1, s1_len, 12345             ; another seed: another hash
    print "%016x  %s (seed 12345)\n", rax, s1
    xxh64 s1, 0, 0                      ; no bytes at all
    print "%016x  (empty)\n", rax
    sys_exit 0
```
```text
45ab6734b21e6968  hello world
06a208d921a7827a  hello worle
dadff1fd84701c05  hello world (seed 12345)
ef46db3751d8e999  (empty)
```

## Notes
- **Same bytes, same hash, on every machine:** the value is defined by Yann Collet's specification (little-endian reads), so it can be stored in files or compared with other programs. A different hash means the data differ; an equal hash means they are *probably* equal (1 in 2^64 by chance), which is why [[hash.inc]] explains when to check the bytes as well.
- For data that arrives in pieces use [[xxh64_init]], [[xxh64_update]] and [[xxh64_final]]; for files [[xxh64_file]].
- A seed that does not fit a signed 32-bit immediate goes through a register: `mov rbx, 0x123456789abcdef0` then `xxh64 buf, len, rbx`.
- Not for passwords, signatures or anything an attacker chooses: use [[sha256]].

## Under the hood
```nasm
    push BUF
    push LEN
    push SEED
    pop rdx
    pop rsi
    pop rdi
    call nk_xxh64
```
[[nk_xxh64]] keeps four 64-bit lanes and eats 32 bytes per step: each lane takes 8 bytes, `lane = rol(lane + bytes * P2, 31) * P1` ([[IMUL]], [[ROL]]). The loop does two steps per pass; the four lanes are independent, so the CPU runs their multiplies in parallel. The tail (under 32 bytes) and a final mixing ("avalanche") make every input bit affect every output bit. Scalar code only: no `cpu_has` check needed.

## See also
- [[xxh64_init]], [[xxh64_update]], [[xxh64_final]], [[xxh64_file]]
- [[sha256]] (secure), [[hex_encode]]
- [[hash.inc]]
