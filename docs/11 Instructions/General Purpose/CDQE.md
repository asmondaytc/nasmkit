---
tags: [instruction, group/arithmetic, group/data-movement]
aliases: [CBW, CWDE]
---
# CDQE

Sign-extend the accumulator in place, doubling its width: `cbw` (al → ax), `cwde` (ax → eax), `cdqe` (eax → rax). Compare [[CQO]], which sign-extends into `rdx` instead.

**Forms:** `cbw` · `cwde` · `cdqe` (64-bit mode only) · no operands · **Extension:** base

## Operation
| Mnemonic | Operation | Bytes |
|---|---|---|
| `cbw` | `ax := SignExtend(al)` (rest of `rax` kept) | `66 98` |
| `cwde` | `eax := SignExtend(ax)` (upper half of `rax` cleared) | `98` |
| `cdqe` | `rax := SignExtend(eax)` | `48 98` |

## Flags
Not affected.

## Examples
```nasm
    mov eax, 0xfffffff0       ; -16 as a 32-bit int (rax = 0x00000000fffffff0)
    cdqe                      ; rax = 0xfffffffffffffff0 = -16

    mov rax, 0x12345678ffff8000
    cwde                      ; eax = 0xffff8000; rax = 0x00000000ffff8000

    mov rax, -1
    mov al, 0x80
    mov ah, 0
    cbw                       ; ax = 0xff80; rax = 0xffffffffffffff80 (bits above 15 kept)
```

## Notes
- `cdqe` is the 2-byte equivalent of `movsxd rax, eax`. Use [[MOVSXD]] for any other register.
- The naming is confusing: `cdq` (no `e`) is a *different* instruction that fills `edx`; see [[CQO]]. Rule of thumb: the "e" forms (`cwde`, `cdqe`) extend inside `rax`; `cwd`/`cdq`/`cqo` spread the sign into `rdx`.
- GAS (AT&T) names: `cbtw`, `cwtl`, `cltq`. See [[GAS vs NASM Syntax]].
- In C: `long x = (int)y;`.

## See also
- [[CQO]], [[MOVSX]], [[MOVSXD]], [[IDIV]]
- [[Operand Sizes and Zero Extension]]
