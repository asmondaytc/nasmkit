---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# sha256_init

Start a streaming SHA-256: add data with [[sha256_update]], get the digest with [[sha256_final]]. For data that does not fit in memory or arrives in pieces.

## Syntax
```nasm
sha256_init CTX
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `CTX` | address of `Sha256_size` bytes (`resb Sha256_size`), any alignment | label, register, `qword [mem]` |

## Result
- No result. `CTX` holds the eight state words, the byte count and up to 63 waiting bytes.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sha256_init.asm - one million 'a' (FIPS 180-4's third example), hashed
; 1000 bytes at a time: the whole message is never in memory
%include "hash.inc"
%include "fmt.inc"
%include "str.inc"

section .bss
ctx:    resb Sha256_size
chunk:  resb 1000
digest: resb SHA256_LEN
hex:    resb SHA256_HEX_LEN + 1

section .text
global _start
_start:
    mem_set chunk, 'a', 1000
    sha256_init ctx
    mov ebx, 1000                       ; 1000 pieces
.more:
    sha256_update ctx, chunk, 1000
    dec ebx
    jnz .more
    sha256_final ctx, digest
    hex_encode hex, digest, SHA256_LEN
    print "%s\n", hex
    sys_exit 0
```
```text
cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0
```

## Notes
- A context is used up by [[sha256_final]]; init it again for the next message.
- Contexts are independent and are plain memory (`struc Sha256` in [[hash.inc]]): several can run side by side, and one can be copied to hash a common prefix only once.

## Under the hood
[[nk_sha256_init]] copies the eight initial words H0..H7 (from FIPS 180-4) into `CTX` and zeroes the counters.

## See also
- [[sha256_update]], [[sha256_final]], [[sha256]]
- [[hash.inc]]
