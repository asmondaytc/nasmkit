---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# parse_hex

Read a hexadecimal number from text, with or without a `0x` prefix: `rax` = the value, `rdx` = where it ended.

## Syntax
```nasm
parse_hex PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | address of the text | label, register, `qword [mem]` |

## Result
- An optional `0x` or `0X`, then hex digits `0-9`, `a-f`, `A-F`, are read.
- `rax` = the value (unsigned), `rdx` = address of the first byte after the digits.
- If there are no hex digits (also a bare `"0x"`), `rax` = 0 and `rdx` = `PTR`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; parse_hex.asm - hex with or without 0x, any letter case
%include "str.inc"
%include "fmt.inc"

cstr h1, "0xDeadBeef"
cstr h2, "ff rest"
cstr h3, "zz"

section .text
global _start
_start:
    parse_hex h1
    print "%s -> %u (0x%x)\n", h1, rax, rax
    parse_hex h2
    print "%s -> %u, stopped at [%s]\n", h2, rax, rdx
    parse_hex h3
    lea rcx, [h3]
    sub rdx, rcx
    print "%s -> %u, used %d bytes (no digits)\n", h3, rax, rdx
    sys_exit 0
```
```text
0xDeadBeef -> 3735928559 (0xdeadbeef)
ff rest -> 255, stopped at [ rest]
zz -> 0, used 0 bytes (no digits)
```

## Notes
- No sign is accepted. More than 16 digits keep only the last 16 (the value wraps).
- Check `rdx == PTR` for "no number", and the byte at `rdx` for what follows, as with [[parse_sdec]].

## Under the hood
[[nk_parse_hex]] skips the prefix, then shifts in 4 bits per digit.

## See also
- [[parse_sdec]], [[parse_udec]], [[print]] (`%x`)
- [[str.inc]]
