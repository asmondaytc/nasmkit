---
tags: [instruction, group/data-movement]
---
# BSWAP

Reverse the byte order of a 32- or 64-bit register: convert between little-endian (x86 native) and big-endian (network byte order).

**Forms:** `bswap r32` · `bswap r64` · **Extension:** base (486+)

## Operation
```text
32-bit: DEST := DEST[7:0] : DEST[15:8] : DEST[23:16] : DEST[31:24]   (upper half of the 64-bit register cleared)
64-bit: the 8 bytes are reversed
```

## Flags
Not affected.

## Examples
```nasm
    mov eax, 0x11223344
    bswap eax                 ; rax = 0x44332211
    mov rdx, 0x1122334455667788
    bswap rdx                 ; rdx = 0x8877665544332211

    ; 16-bit swap: there is no bswap r16, use a rotate
    mov eax, 0x1234
    rol ax, 8                 ; ax = 0x3412
```

## Notes
- **No 16-bit form in hardware.** The manuals call `bswap r16` undefined. NASM 3.01 accepts `bswap ax` but quietly emits `xchg al, ah` (`86 c4`), which only exists for `ax`, `bx`, `cx`, `dx`. Write what you mean: `rol r16, 8` works for every 16-bit register, `xchg al, ah` for `ax`. `examples/echo_server.asm` converts the port number to network byte order at run time with `xchg al, ah` (and at assembly time with the `htons(x)` single-line macro from `syscalls.inc`). See [[Example - echo_server]], [[Socket Constants]].
- To load or store with a byte swap in one step, use [[MOVBE]].
- In C: `__builtin_bswap32()`, `__builtin_bswap64()`, `htonl()`, `ntohl()` on x86 compile to `bswap`.

## See also
- [[MOVBE]], [[ROL]], [[XCHG]]
- [[Recipe - TCP Server]]
