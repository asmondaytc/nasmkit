---
tags: [instruction, group/flags]
aliases: [SAHF]
---
# LAHF

`lahf` copies the low byte of RFLAGS (SF, ZF, AF, PF, CF) into `ah`. `sahf` does the reverse: it loads those five flags from `ah`. OF is not included.

**Forms:** `lahf` (`9F`) · `sahf` (`9E`) · **Extension:** base; in 64-bit mode they need CPUID `0x80000001` ECX bit 0 (`LAHF-SAHF`, Linux flag `lahf_lm`). Every x86-64 CPU made since about 2006 has it; the very first AMD64 and Intel 64 processors did not.

## Operation
```text
lahf:  ah = SF:ZF:0:AF:0:PF:1:CF        ; bit 7 .. bit 0
sahf:  SF, ZF, AF, PF, CF = ah bits 7, 6, 4, 2, 0
```

| Bit of `ah` | 7 | 6 | 5 | 4 | 3 | 2 | 1 | 0 |
|---|---|---|---|---|---|---|---|---|
| Flag | SF | ZF | 0 | AF | 0 | PF | 1 | CF |

## Flags
`lahf`: not affected. `sahf`: SF, ZF, AF, PF, CF loaded from `ah`; OF unchanged.

## Examples
```nasm
    mov eax, 0
    cmp eax, 1              ; 0 - 1: CF=1, SF=1, AF=1, PF=1, ZF=0
    lahf                    ; ah = 0x97 = 1001 0111b
```
Checked on this machine: `ah` = `0x97`.

Save and restore the arithmetic flags around code that clobbers them, without the cost of `pushf`/`popf`:
```nasm
    lahf                    ; ah = flags
    mov bl, ah
    ; ... code that changes flags but not bl ...
    mov ah, bl
    sahf                    ; flags back (except OF)
```

## Notes
- **OF is not saved.** If you need OF too, use `seto al` along with `lahf` (that is what compilers do), or [[PUSHF]].
- `sahf` after `fnstsw ax` was the classic way to move x87 comparison results into the flags; `fcomi` and SSE's [[COMISD]] made it unnecessary. See [[x87 FPU]].
- `lahf` writes `ah`, so it disturbs `rax`'s bits 8–15 only. `ah` cannot be used in an instruction with a REX prefix (no `mov r8b, ah`). See [[Operand Sizes and Zero Extension]].

## See also
- [[Flags Register]]
- [[PUSHF]] (POPF): all of RFLAGS
- [[SETcc]]: one flag into a byte
- [[CPU Feature Detection]]
