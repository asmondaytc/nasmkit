---
tags: [macro, layer/map]
layer: "[[map.inc]]"
---
# map_getn

[[map_get]] with the key given as pointer + length.

## Syntax
```nasm
map_getn M, PTR, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `M` | address of a 32-byte `Map` (a `resb Map_size` in `.bss`, a local, or a heap block) | label, register |
| `PTR` | address of the key's first byte | label, register, `qword [mem]` |
| `LEN` | key length in bytes (no NUL needed) | register, immediate, `qword [mem]` |

## Result
- `rax` = value, `rdx` = 1 if found; absent: both 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; map_getn.asm - look up a token without copying it
%include "map.inc"
%include "proc.inc"
%include "str.inc"
%include "fmt.inc"

section .data
cursor: dq query
query:  db "red green purple", 0

section .bss
colors: resb Map_size

section .text
global _start
_start:
    map_init colors
    map_set colors, "red", 0xff0000
    map_set colors, "green", 0x00ff00
.token:
    next_token cursor, " "
    test rax, rax
    jz .done
    mov rbx, rax
    mov r12, rdx
    map_getn colors, rbx, r12
    .if rdx
        print "%S = #%06x\n", rbx, r12, rax
    .else
        print "%S: unknown\n", rbx, r12
    .endif
    jmp .token
.done:
    map_free colors
    sys_exit 0
```
```text
$ ./build/map_getn
red = #ff0000
green = #00ff00
purple: unknown
```

## Notes
- No copy and no NUL are needed: a token can be looked up where it lies in the input line.

## Under the hood
[[nk_map_getn]]: FNV-1a hash of the bytes, then linear probing, comparing hash, length and bytes.

## See also
- [[map_get]], [[map_slotn]], [[next_token]], [[map.inc]]
