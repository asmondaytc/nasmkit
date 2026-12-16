---
tags: [instruction, group/arithmetic, group/conditional]
---
# CMP

Compare two operands: compute `first - second`, set the flags as [[SUB]] would, and throw the result away. Almost always followed by a [[Jcc]], [[SETcc]] or [[CMOVcc]].

**Forms:** `cmp r/m, r` · `cmp r, r/m` · `cmp r/m, imm8/imm32` (sign-extended) · `cmp al/ax/eax/rax, imm` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
TEMP := FIRST - SECOND    ; flags set from TEMP, operands unchanged
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| FIRST < SECOND unsigned | signed overflow of the subtraction | top bit of difference | FIRST = SECOND | borrow from bit 4 | parity of low byte |

## Which jump after `cmp a, b`

| C condition | signed | unsigned |
|---|---|---|
| `a == b` | `je` | `je` |
| `a != b` | `jne` | `jne` |
| `a < b` | `jl` | `jb` |
| `a <= b` | `jle` | `jbe` |
| `a > b` | `jg` | `ja` |
| `a >= b` | `jge` | `jae` |

The CPU does not know whether your numbers are signed: **you** choose by picking the condition. "Less/greater" are signed, "below/above" are unsigned. See [[Condition Codes]].

## Examples
```nasm
    mov eax, -1
    cmp eax, 1                ; SF=1, OF=0, CF=0
    jl .neg                   ; taken:     -1 < 1 signed
    ja .big                   ; would also be taken: 0xffffffff > 1 unsigned

    mov eax, 1
    cmp eax, -1               ; CF=1 (1 < 0xffffffff unsigned), SF=0, OF=0: 1 > -1 signed

    ; loop i = 0 .. n-1
    xor ecx, ecx
.top:
    ; ... body ...
    inc ecx
    cmp ecx, 10
    jb .top

    ; is rax an error value from a syscall (-4095..-1)?  This is what jerr does.
    cmp rax, -4095
    jae .error
```

## Notes
- **Operand order:** NASM (Intel syntax) `cmp a, b` then `jl` means "jump if a < b". GAS (AT&T) reverses the operands. See [[GAS vs NASM Syntax]].
- **Comparing with zero:** `test rax, rax` is shorter than `cmp rax, 0` and sets ZF and SF the same way (it clears CF and OF, which `cmp x, 0` also leaves clear). See [[TEST]].
- **Immediates are sign-extended:** `cmp rax, 0xffffffff` is out of range for a 64-bit compare; NASM warns and compares with -1. Load large constants into a register.
- **Memory operands need a size with an immediate:** `cmp byte [rsi], 0`.
- The nasmkit macros [[jerr]] and [[or_die]] are `cmp rax, -4095` / `jae`: an unsigned trick that catches exactly the range -4095..-1. See [[Error Handling]].
- Compare and branch "fuse" into one micro-op on modern CPUs when the [[Jcc]] immediately follows. See [[Instruction Performance Basics]].

## See also
- [[Jcc]], [[SETcc]], [[CMOVcc]], [[Condition Codes]], [[Flags Register]]
- [[SUB]], [[TEST]], [[CMPXCHG]]
