---
tags: [instruction, group/arithmetic]
aliases: [CWD, CDQ]
---
# CQO

Fill `rdx` with copies of the sign bit of `rax`, so that `rdx:rax` holds `rax` sign-extended to 128 bits. The standard set-up before a signed [[IDIV]]. `cdq` and `cwd` do the same for `edx:eax` and `dx:ax`.

**Forms:** `cwd` · `cdq` · `cqo` (64-bit mode only) · no operands · **Extension:** base

## Operation
| Mnemonic | Operation | Bytes |
|---|---|---|
| `cwd` | `dx := (ax < 0) ? 0xffff : 0` (rest of `rdx` kept) | `66 99` |
| `cdq` | `edx := (eax < 0) ? 0xffffffff : 0` (upper half of `rdx` cleared) | `99` |
| `cqo` | `rdx := (rax < 0) ? 0xffffffffffffffff : 0` | `48 99` |

`rax` is not changed.

## Flags
Not affected.

## Examples
```nasm
    mov rax, -5
    mov rdx, 7
    cqo                       ; rdx = 0xffffffffffffffff, rax still -5

    mov eax, -5
    cdq                       ; edx = 0xffffffff (rdx = 0x00000000ffffffff)

    ; signed division: rax = rax / rcx
    cqo
    idiv rcx

    ; branch-free sign: rdx = (rax < 0) ? -1 : 0
    cqo
    ; branch-free abs: rax = |rax|
    cqo
    xor rax, rdx
    sub rax, rdx
```

## Notes
- **Before `idiv`, `cqo` is mandatory**: `xor edx, edx` gives wrong results for negative dividends. Before an unsigned [[DIV]], use `xor edx, edx` instead.
- `cqo` is equivalent to `mov rdx, rax` / `sar rdx, 63`, in 2 bytes.
- The abs idiom: with rdx = -1, `xor` gives `~x` and `sub` adds 1, so `-x`; with rdx = 0 nothing changes. It returns INT64_MIN unchanged for INT64_MIN.
- GAS names: `cwtd`, `cltd`, `cqto`.

## See also
- [[IDIV]], [[CDQE]], [[SAR]], [[NEG]]
