---
tags: [instruction, group/data-movement, group/conditional]
---
# CMOVcc

Conditional move: copy the source to the destination only if a condition on the flags is true. A branch-free way to write `x = cond ? a : b`.

**Forms:** `cmovcc r16/r32/r64, r/m` (same size; no 8-bit form, no immediate) · `cc` is any condition code: `cmove`, `cmovne`, `cmovl`, `cmovb`, `cmova`, `cmovs`, … · **Extension:** CMOV (every x86-64 CPU has it)

## Operation
```text
TEMP := SRC                      ; memory source is ALWAYS read, even if the condition is false
if condition(cc, RFLAGS):
    DEST := TEMP
if operand size is 32:
    DEST[63:32] := 0             ; ALWAYS, even if the condition is false
```

The condition codes are the same as for [[Jcc]] and [[SETcc]]:

| Suffix | Condition | Flags | Typical meaning after `cmp a, b` |
|---|---|---|---|
| `e` / `z` | equal / zero | ZF=1 | a == b |
| `ne` / `nz` | not equal | ZF=0 | a != b |
| `l` / `nge` | less (signed) | SF≠OF | a < b signed |
| `le` / `ng` | less or equal (signed) | ZF=1 or SF≠OF | a <= b signed |
| `g` / `nle` | greater (signed) | ZF=0 and SF=OF | a > b signed |
| `ge` / `nl` | greater or equal (signed) | SF=OF | a >= b signed |
| `b` / `c` / `nae` | below (unsigned) | CF=1 | a < b unsigned |
| `be` / `na` | below or equal | CF=1 or ZF=1 | a <= b unsigned |
| `a` / `nbe` | above | CF=0 and ZF=0 | a > b unsigned |
| `ae` / `nc` / `nb` | above or equal | CF=0 | a >= b unsigned |
| `s` / `ns` | sign / not sign | SF=1 / SF=0 | result negative / not |
| `o` / `no` | overflow / no overflow | OF=1 / OF=0 | |
| `p` / `pe`, `np` / `po` | parity even / odd | PF=1 / PF=0 | |

Full explanation in [[Condition Codes]].

## Flags
Not affected (read only).

## Examples
```nasm
    ; eax = max(ecx, edx), signed
    mov ecx, 5
    mov edx, 9
    mov eax, ecx
    cmp ecx, edx
    cmovl eax, edx            ; ecx < edx, so eax = 9

    ; eax = min(eax, ecx), unsigned
    mov eax, 10
    mov ecx, 20
    cmp eax, ecx
    cmova eax, ecx            ; 10 is not above 20: eax stays 10

    ; absolute value of rax (see NEG)
    mov rdx, rax
    neg rax                   ; rax = -x, SF set if -x is negative
    cmovs rax, rdx            ; if -x < 0, x was positive: take x back
```

## Notes
- **The 32-bit form always clears the upper half** of the destination, even when the condition is false. Verified: `mov rax, -1` / `cmp edx, edx` / `cmovne eax, edx` leaves rax = 0x00000000ffffffff. If you need to keep a 64-bit value, use the 64-bit form.
- **A memory source is always read.** `cmovne rax, [ptr]` faults if `ptr` is invalid, even when the condition is false (verified: SIGSEGV with ZF=1). So `cmov` cannot replace `if (p) x = *p;`.
- **No 8-bit form and no immediate source.** Put the constant in a register first: `mov ecx, 1` / `cmovz eax, ecx`.
- **When to use it:** when the condition is unpredictable (data-dependent, about 50/50), `cmov` avoids branch mispredictions. When the branch is predictable, a [[Jcc]] is often as fast or faster, because `cmov` waits for both inputs. Compilers emit `cmov` for `?:` with simple operands.
- In C: `x = (a < b) ? b : a;`

## See also
- [[Jcc]], [[SETcc]], [[Condition Codes]], [[Flags Register]]
- [[CMP]], [[TEST]], [[SBB]] (branch-free masks)
