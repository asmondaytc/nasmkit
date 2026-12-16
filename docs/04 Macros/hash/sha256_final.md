---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# sha256_final

Finish a streaming SHA-256: the 32-byte digest of everything added goes to `OUT`. The context is used up.

## Syntax
```nasm
sha256_final CTX, OUT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `CTX` | address of the context | label, register, `qword [mem]` |
| `OUT` | address of 32 bytes for the digest | label, register, `qword [mem]` |

## Result
- 32 bytes at `OUT`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sha256_final.asm - the digest of an empty message, and starting over
%include "hash.inc"
%include "fmt.inc"

cstr abc, "abc"

section .bss
ctx:    resb Sha256_size
digest: resb SHA256_LEN
hex:    resb SHA256_HEX_LEN + 1

section .text
global _start
_start:
    sha256_init ctx                     ; nothing added
    sha256_final ctx, digest
    hex_encode hex, digest, SHA256_LEN
    print "empty: %s\n", hex
    sha256_init ctx                     ; init again before reuse
    sha256_update ctx, abc, abc_len
    sha256_final ctx, digest
    hex_encode hex, digest, SHA256_LEN
    print "abc:   %s\n", hex
    sys_exit 0
```
```text
empty: e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
abc:   ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
```

## Notes
- Padding goes into the context's buffer, so the context cannot continue afterwards: [[sha256_init]] it again before the next message. (A running digest: copy the context, final the copy.)

## Under the hood
[[nk_sha256_final]] appends `0x80`, zeros up to byte 56 of a block (one extra block when fewer than 9 bytes are free) and the message length in bits as a big-endian qword, hashes the last block(s), and stores H0..H7 byte-swapped ([[BSWAP]]).

## See also
- [[sha256_init]], [[sha256_update]], [[sha256]], [[hex_encode]]
- [[hash.inc]]
