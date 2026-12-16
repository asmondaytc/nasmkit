---
tags: [instruction, group/control-flow]
---
# Jcc

Conditional jump: jump to a label if a condition on the flags holds, otherwise fall through to the next instruction. `cc` is one of the condition codes: `je`, `jne`, `jl`, `jb`, `ja`, and so on.

**Forms:** `jcc rel8` (short) · `jcc rel32` (near) · **Extension:** base

## Operation
```text
if condition(cc, RFLAGS):
    rip = address of next instruction + sign_extend(displacement)
```

| Form | Encoding | Reach |
|---|---|---|
| `je short label` | `7x cb` (2 bytes) | −128 … +127 |
| `je label` (near) | `0F 8x cd` (6 bytes) | ±2 GiB |

There is no indirect conditional jump and no conditional call or return: jump over a `call`, or use a [[CMOVcc]] to pick the target first. NASM chooses short or near automatically.

## The conditions
The full table (with every alias) is in [[Condition Codes]]. The ones you use daily:

| After `cmp a, b` | Signed | Unsigned |
|---|---|---|
| a == b | `je` / `jz` | `je` / `jz` |
| a != b | `jne` / `jnz` | `jne` / `jnz` |
| a < b | `jl` / `jnge` | `jb` / `jc` / `jnae` |
| a <= b | `jle` / `jng` | `jbe` / `jna` |
| a > b | `jg` / `jnle` | `ja` / `jnbe` |
| a >= b | `jge` / `jnl` | `jae` / `jnc` / `jnb` |

Single-flag tests: `js`/`jns` (sign), `jo`/`jno` (overflow), `jp`/`jpe`, `jnp`/`jpo` (parity), `jc`/`jnc` (carry).

**Less/greater** are for signed numbers; **below/above** are for unsigned numbers and addresses. Using the wrong family is the most common bug in hand-written comparisons.

## Flags
Not affected (it only reads them).

## Examples
```nasm
    cmp rax, 10
    jae .too_big            ; unsigned: rax >= 10 (also catches "negative" values)

    test rdi, rdi
    jz  .null               ; rdi == 0

    sub rcx, 1
    jnz .loop               ; loop while rcx != 0

    add rax, rbx
    jo  .overflow           ; signed overflow
    jc  .carry              ; unsigned overflow
```

```nasm
    mov eax, -1
    cmp eax, 1
    jl  .signed_less        ; taken:      -1 < 1
    jb  .unsigned_below     ; not taken:  0xFFFFFFFF is not below 1
```

## Notes
- **Check the result of a syscall** with [[jerr]] (`cmp rax, -4095` / `jae`) rather than `js`: `jerr` tests exactly the kernel's error range, −4095 … −1. See [[Error Handling]].
- **Macro-fusion.** A `cmp` or `test` directly followed by a `jcc` is decoded as one operation on modern Intel and AMD cores (Intel also fuses `add`/`sub`/`and`/`inc`/`dec` with many conditions). Keep them adjacent. See [[Instruction Performance Basics]].
- **`jcxz`/`jecxz`/`jrcxz`** test a register, not the flags: see [[JRCXZ]].
- Flags are only as fresh as the last instruction that wrote them. `mov`, `lea`, `push`, `pop`, `call` and most SSE moves leave them alone, so a `jcc` can sit a few instructions after its `cmp`; a `print_*` macro or any call in between destroys them.
- Branch hints (`2E`/`3E` prefixes) are ignored by most CPUs in use; a few recent Intel cores honour the `3E` "taken" hint again. NASM never adds them; you do not need them.

## See also
- [[Condition Codes]]: the complete table
- [[Flags Register]]
- [[CMP]], [[TEST]]: set flags without storing a result
- [[SETcc]], [[CMOVcc]]: branch-free use of the same conditions
- [[JMP]], [[LOOP]], [[JRCXZ]]
- [[if|.if]], [[while|.while]]: nasmkit picks the right `jcc` from `<`, `u<`, `==`…
