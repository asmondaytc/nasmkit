---
tags: [instruction, group/flags]
aliases: [STC, CMC]
---
# CLC

Change the carry flag directly: `clc` clears it, `stc` sets it, `cmc` complements (inverts) it. No other flag changes.

**Forms:** `clc` (`F8`) · `stc` (`F9`) · `cmc` (`F5`) · **Extension:** base

## Operation
```text
clc:  CF = 0
stc:  CF = 1
cmc:  CF = not CF
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 0 / 1 / inverted | — | — | — | — | — |

## Examples
Return a success/failure bit in CF from your own function (an old DOS/BIOS convention that is still handy in pure-assembly code):
```nasm
check_digit:                ; al = character; CF = 1 if not a digit
    cmp al, '0'
    jb  .bad
    cmp al, '9'
    ja  .bad
    clc
    ret
.bad:
    stc
    ret

    ; caller
    call check_digit
    jc   .not_a_digit
```

Start a multi-word addition with a clean carry, so the first word can use `adc` like the rest:
```nasm
    clc
.next:
    mov rax, [rsi]
    adc [rdi], rax
    ; ... advance with lea / loop, which keep CF ...
```

## Notes
- `xor reg, reg` also clears CF (and OF), and is often already there; `clc` is for when no register can be spared.
- After `cmc`, CF is the inverse of what the last instruction produced; `cmc` after `cmp` turns "below" into "above or equal" for a following `adc`/`sbb`.
- The direction flag has its own pair, [[CLD]]/`std`. There is no instruction to set or clear ZF, SF or OF directly; use an arithmetic instruction, [[LAHF|SAHF]] or `popf`.

## See also
- [[Flags Register]]
- [[ADC]], [[SBB]], [[RCL]]: instructions that consume CF
- [[LOOP]]: a loop that keeps CF
- [[CLD]], [[LAHF]], [[PUSHF]]
