---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# hex_encode

Write bytes as lowercase hexadecimal text, two digits per byte, with a NUL at the end: the usual way to print a digest.

## Syntax
```nasm
hex_encode DST, SRC, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DST` | address of `2*LEN + 1` bytes for the text | label, register, `qword [mem]` |
| `SRC` | address of the bytes | label, register, `qword [mem]` |
| `LEN` | number of bytes | immediate, register, `qword [mem]` |

## Result
- `2*LEN` characters `0-9a-f` and a NUL at `DST`; `rax` = `DST`, so it can go straight to [[print]] `%s`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, the `xmm` registers

## Example
```nasm
; hex_encode.asm - bytes as text, two lowercase digits each
%include "hash.inc"
%include "fmt.inc"

section .data
bytes:  db 0xde, 0xad, 0xbe, 0xef, 0x00, 0x01, 0x7f, 0xff
section .bss
hex:    resb 2 * 8 + 1

section .text
global _start
_start:
    hex_encode hex, bytes, 8
    print "%s\n", rax                   ; rax = hex
    hex_encode hex, bytes, 2            ; only the first two
    print "%s\n", hex
    sys_exit 0
```
```text
deadbeef00017fff
dead
```

## Notes
- For a SHA-256 digest: `DST` of `SHA256_HEX_LEN + 1` (65) bytes.
- An xxh64 value is a number, not bytes in memory: print it with `print "%016x", rax` instead (the same text `xxhsum` shows).
- Bytes in memory order: the first byte gives the first two digits.

## Under the hood
[[nk_hex_encode]] looks both halves of each byte up in a 16-byte table `0123456789abcdef`.

## See also
- [[sha256]], [[print]]
- [[hash.inc]]
