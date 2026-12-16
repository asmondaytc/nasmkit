---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# sha256_update

Add bytes to a streaming SHA-256 started with [[sha256_init]]. Pieces of any size give the same digest as [[sha256]] of everything at once.

## Syntax
```nasm
sha256_update CTX, BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `CTX` | address of the context | label, register, `qword [mem]` |
| `BUF` | address of the bytes | label, register, `qword [mem]` |
| `LEN` | how many (0 does nothing) | immediate, register, `qword [mem]` |

## Result
- No result; `CTX` is updated.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sha256_update.asm - hash the lines of a text one by one, then all at once
%include "hash.inc"
%include "fmt.inc"
%include "file.inc"

cstr text, "one", 10, "two", 10, "three", 10

section .bss
ctx:    resb Sha256_size
digest: resb SHA256_LEN
hex:    resb SHA256_HEX_LEN + 1
cursor: resq 1

section .text
global _start
_start:
    sha256_init ctx
    mov qword [cursor], text
.line:
    next_line cursor                    ; rax = line, rdx = length
    test rax, rax
    jz .done
    mov rbx, rax
    lea r12, [rdx + 1]                  ; with its newline
    sha256_update ctx, rbx, r12
    jmp .line
.done:
    sha256_final ctx, digest
    hex_encode hex, digest, SHA256_LEN
    print "by lines: %s\n", hex
    sha256 text, text_len, digest
    hex_encode hex, digest, SHA256_LEN
    print "at once:  %s\n", hex
    sys_exit 0
```
```text
by lines: b6285c57e8797db5d4c51c80d6f11938afda9b11c6a003549709189e9b4b92a2
at once:  b6285c57e8797db5d4c51c80d6f11938afda9b11c6a003549709189e9b4b92a2
```

## Notes
- Bytes are collected in the context until a 64-byte block is complete; whole blocks are hashed straight from `BUF`. Large pieces (4 KiB and up) are fastest.
- Do not call it after [[sha256_final]] without a new [[sha256_init]].

## Under the hood
[[nk_sha256_update]]: complete a waiting block, run all whole blocks of `BUF` through the block routine in one call, keep the rest (`LEN mod 64` bytes).

## See also
- [[sha256_init]], [[sha256_final]], [[sha256]]
- [[hash.inc]]
