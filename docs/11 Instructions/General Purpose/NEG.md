---
tags: [instruction, group/arithmetic]
---
# NEG

Two's-complement negation: replace the operand with `0 - operand`.

**Forms:** `neg r/m8` · `neg r/m16` · `neg r/m32` · `neg r/m64` · **Extension:** base

## Operation
```text
CF   := (DEST != 0)
DEST := 0 - DEST
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 0 if the operand was 0, else 1 | 1 only for the most negative value (0x80…) | top bit | result = 0 | borrow from bit 4 | parity of low byte |

## Examples
```nasm
    mov eax, 5
    neg eax                   ; eax = 0xfffffffb (-5), CF=1, SF=1

    mov eax, 0
    neg eax                   ; eax = 0, CF=0, ZF=1

    mov eax, 0x80000000
    neg eax                   ; eax = 0x80000000 (unchanged!), OF=1, CF=1

    ; absolute value: rax = |rax|
    mov rdx, rax
    neg rax                   ; rax = -x
    cmovs rax, rdx            ; if -x is negative, x was positive: restore it
                              ; x = -5 -> 5,  x = 5 -> 5

    ; reverse subtract: rax = 10 - rax
    neg rax
    add rax, 10               ; rax = 3 -> 7
```

## Notes
- **The most negative number has no positive partner.** `neg` of 0x8000000000000000 gives the same value and sets OF. The `abs` idiom above returns 0x8000000000000000 for it (as C's `labs(LONG_MIN)` does: undefined in C, this value in practice).
- **CF = "was non-zero"**: `neg rax` / `sbb edx, edx` gives edx = -1 if rax was non-zero, 0 otherwise.
- **Syscall errors:** Linux returns `-errno` in `rax`. nasmkit's [[die]] and [[eprint_errno]] use `neg` to turn it back into a positive errno. `nk_fput_sdec` (behind [[print_sdec]]) negates negative numbers before printing the digits. See [[Error Handling]].
- In C: `x = -x;`. Negating to subtract (`a + (-b)`) is not needed; there is [[SUB]].

## See also
- [[NOT]] (one's complement: `neg x` = `not x` + 1), [[SUB]], [[CMOVcc]], [[SBB]]
- [[Flags Register]]
