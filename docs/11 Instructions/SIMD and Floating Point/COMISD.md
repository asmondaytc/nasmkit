---
tags: [instruction, group/sse-compare]
aliases: [UCOMISD, COMISS, UCOMISS]
---
# COMISD

Compare two scalar doubles and set ZF, PF and CF in `rflags`, so a conditional jump can follow. `ucomisd` is the same except for when it reports an invalid-operation exception; `comiss`/`ucomiss` compare floats. They set the flags the way an **unsigned** integer [[CMP]] would, plus PF for "unordered" (a NaN).

**Forms:** `comisd xmm1, xmm2/m64` · `ucomisd xmm1, xmm2/m64` · `comiss`, `ucomiss` (`m32`) · VEX: `vcomisd`, `vucomisd`, … (same 2 operands) · **Extension:** SSE2 (`ss`: SSE; VEX: AVX)

## Operation
```text
if xmm1 or src is NaN:      ZF, PF, CF := 1, 1, 1      (unordered)
else if xmm1 > src:         ZF, PF, CF := 0, 0, 0
else if xmm1 < src:         ZF, PF, CF := 0, 0, 1
else (equal):               ZF, PF, CF := 1, 0, 0
OF, SF, AF := 0
comisd:  MXCSR.IE := 1 if either operand is any NaN
ucomisd: MXCSR.IE := 1 only if either operand is a signaling NaN
```
`-0.0` and `+0.0` compare equal.

## Flags
| CF | PF | ZF | OF | SF | AF |
|---|---|---|---|---|---|
| less or unordered | unordered | equal or unordered | 0 | 0 | 0 |

Checked on this machine: after `add al, 1` with `al = 0x7f` (OF, SF, AF set), `ucomisd xmm0, xmm0` with 1.0 leaves `eflags = [ ZF IF ]`: equal, and OF, SF, AF cleared.

## Examples
```nasm
    ucomisd xmm0, xmm1
    ja .greater             ; xmm0 > xmm1          (false for NaN)
    jb .less                ; xmm0 < xmm1          (TRUE for NaN: test jp first if NaN is possible)
    ; equal (or NaN)

    ucomisd xmm0, xmm0      ; a value compared with itself
    jp .is_nan              ; unordered only when it is NaN
```

Which jump after `ucomisd a, b` (the full table, with a program that checks every case, is in [[Floating-Point Comparisons#comisd and ucomisd - flags and branches]]):

| Condition | Jump | Taken on NaN? |
|---|---|---|
| `a > b` | `ja` | no |
| `a >= b` | `jae` | no |
| `a < b` | `jb` | yes |
| `a <= b` | `jbe` | yes |
| `a == b` | `je` | yes |
| `a != b` | `jne` | no |
| unordered | `jp` | yes |

To get NaN-safe `a < b`, swap the operands and use `ja`: `ucomisd xmm1, xmm0` + `ja` means `xmm0 < xmm1`, and is false for NaN. gcc compiles `a < b` exactly this way (`comisd xmm1, xmm0` + `seta`).

Exactly equal and not NaN:
```nasm
    ucomisd xmm0, xmm1
    jne .different
    jp .different           ; NaN: ZF was 1 but it is not equal
    ; equal
```

## Notes
- **Do not use `jg`, `jl`, `jge`, `jle`** after these instructions: they test SF and OF, which are always 0 here, so `jg` behaves like `jne`.
- `setcc` and `cmovcc` use the same conditions: `seta al`, `cmovb rax, rcx` ([[SETcc]], [[CMOVcc]]).
- `comisd` vs `ucomisd`: with exceptions masked (the default) the only difference is the sticky MXCSR.IE flag (checked: `comisd` with a quiet NaN sets it, `ucomisd` does not). Use `ucomisd` unless you rely on IE.
- Only lane 0 is compared. For packed compares producing masks, see `cmppd` in [[Floating-Point Comparisons]].
- The x87 equivalent is `fcomi`/`fucomi`, which sets the same flags ([[x87 FPU]]).

## See also
- [[if|.if]]: with `proc.inc`, `.if xmm0 f< xmm1` emits `ucomisd` plus the right jumps (NaN handled as in C)
- [[Floating-Point Comparisons]]
- [[Jcc]], [[Condition Codes]], [[Flags Register]]
- [[MINSD]]
- [[Doubles and SSE Registers]]
