---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".if"]
macro: ".if"
---
# .if

Run a block of code only when a condition holds. It is the start of an `.if` / [[elseif|.elseif]] / [[else|.else]] / [[endif|.endif]] block, and this note is also the reference for how **every** nasmkit condition works (`.while`, `.until`, `.break`, `.continue` use the same rules).

## Syntax
```nasm
.if CONDITION
    ...                     ; runs when CONDITION is true
.endif
```
`CONDITION` is one of:

| Form | Example | True when |
|---|---|---|
| `LEFT OP RIGHT` | `.if rax < rbx` | the comparison holds (see the operator table) |
| a flag name | `.if carry`, `.if !zero` | the flag is set (or clear, with `!`) |
| a single operand | `.if rax`, `.if byte [rsi]` | the operand is not zero |
| a constant | `.if 0`, `.while 1` | the number is not zero; decided while assembling: no compare is emitted |
| several comparisons joined by `&&` | `.if rax > 0 && rbx > 0` | all of them hold |
| several comparisons joined by `\|\|` | `.if rax == 0 \|\| rbx == 0` | at least one holds |

## Parameters

### Operators

**Spaces around the operator are required**: `rax > 10`, not `rax>10`. Signed and unsigned comparisons are different operators, because the CPU needs different jumps for them (see [[Condition Codes]]).

| Operator | Meaning | Kind | Jump emitted when the condition is **false** |
|---|---|---|---|
| `==` | equal | — | `jne` |
| `!=` | not equal | — | `je` |
| `<` | less than | signed | `jge` |
| `<=` | less or equal | signed | `jg` |
| `>` | greater than | signed | `jle` |
| `>=` | greater or equal | signed | `jl` |
| `u<` | below | unsigned | `jae` |
| `u<=` | below or equal | unsigned | `ja` |
| `u>` | above | unsigned | `jbe` |
| `u>=` | above or equal | unsigned | `jb` |

Use the **signed** operators for numbers that can be negative (C `long`, `int`). Use the **unsigned** ones for sizes, counts, addresses, characters and anything that is never negative: as an unsigned number, `-1` is the largest value there is.

### Operands

| Rule | Why |
|---|---|
| `LEFT` is a register or a sized memory operand: `rax`, `qword [n]`, `byte [rsi]` | `cmp` needs to know the size; NASM 3.01 would otherwise guess silently (see [[NASM Syntax Basics#Always give a size when no register fixes it]]) |
| `RIGHT` is a register, an immediate, or memory if `LEFT` is a register: `rax < [limit]` | the register gives the size |
| An immediate on the left is swapped: `.if 10 < rcx` becomes `cmp rcx, 10` with the mirrored jump | `cmp` cannot take an immediate as its first operand |
| Immediates must fit in a signed 32 bits | the `cmp` instruction's limit; load larger values into a register |
| Proc argument and local names work: `.if qword [count] > 0` | they are `rbp`-relative addresses (see [[proc]]) |

### Flag names

`zero`, `carry`, `sign`, `overflow`, `parity`, and their negations `!zero`, `!carry`, `!sign`, `!overflow`, `!parity`. They test the flags as they are: put the instruction that sets them right before the `.if`.

### && and ||

Conditions joined with `&&` or `||` are evaluated **left to right with short-circuit**: `&&` stops at the first false part, `||` at the first true one, exactly like C. One condition cannot mix `&&` and `||`; use nested `.if` blocks or [[elseif|.elseif]] instead.

## Result
The block runs or is skipped. Nothing else changes: a condition becomes one `cmp` or `test` (or nothing, for a flag name) plus one conditional jump per comparison.

## Registers
- **Clobbers:** the flags (`cmp`/`test` set them); no general-purpose register
- **Preserves:** every register

## Example
```nasm
; signed.asm - the same bits compared signed and unsigned
%include "proc.inc"
%include "io.inc"

section .text
global _start
_start:
    mov rax, -1                 ; 0xffffffffffffffff
    mov rbx, 1
    .if rax < rbx
        print_lit "signed:   -1 < 1", 10
    .endif
    .if rax u> rbx
        print_lit "unsigned: 0xffffffffffffffff > 1", 10
    .endif
    sys_exit 0
```
```text
signed:   -1 < 1
unsigned: 0xffffffffffffffff > 1
```

## Notes
- **The macros that print change `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`.** `print_lit` is a `write` system call, so afterwards `rax` holds the number of bytes written. `.if rax` straight after printing tests that count, not your value. Reload the value, or keep it in `rbx`, `r12`–`r15` or a [[local]]. See [[Clobbered Registers]].
- **Mistakes stop the build with one clear message** (NASM `%fatal`):
  ```text
  prog.asm:7: fatal: condition operand [x] needs a size: write byte/word/dword/qword [...]
  prog.asm:7: fatal: condition rax>5: put spaces around the operator (rax > 10, not rax>10)
  prog.asm:5: fatal: a condition cannot mix && and ||: use nested .if or .elseif
  ```
- An `.if` that is never closed with [[endif|.endif]] inside a [[proc]] is caught at `endproc` (`unclosed .if before endproc`). Outside a proc, the build fails with ``symbol `..@4.next0' not defined`` (the number varies), which means a missing `.endif`.
- Comparisons of doubles (`ucomisd`) are not supported by the operators: compare with `ucomisd` yourself, then use the flag names. Note that after `ucomisd`, `carry` is the "below" condition, and a NaN sets `zero`, `carry` and `parity` (see [[Floating-Point Comparisons]]).
- **Constant conditions** cost nothing at run time: `.if 0` assembles to one `jmp` over the block (a quick way to switch code off), `.if 1` to nothing at all. The useful one is [[while|.while]] `1`, a loop that only ends through [[break|.break]] (or [[return]]).
- Labels made by `.if` start with `..@`, so they never interfere with your `.local` labels.

## Under the hood
Every `.if` pushes a context on NASM's context stack (see [[Context Stack]]); [[endif|.endif]] pops it. What a few conditions compile to (`objdump -d -M intel`, nasmkit's own labels left in):

```nasm
    .if rax == 5            ; cmp rax,0x5          / jne  ..end
    .if rax < rbx           ; cmp rax,rbx          / jge  ..end
    .if rax u< rbx          ; cmp rax,rbx          / jae  ..end
    .if qword [x] >= 10     ; cmp QWORD PTR [x],0xa / jl  ..end
    .if 10 < rcx            ; cmp rcx,0xa          / jle  ..end   (swapped)
    .if rax                 ; test rax,rax         / je   ..end
    .if byte [rsi]          ; cmp BYTE PTR [rsi],0x0 / je ..end
    .if carry               ;                        jae  ..end
```

`&&` and `||`, from the same listing:

```text
.if rax > 0 && rbx > 0          .if rax == 0 || rbx == 0
  cmp    rax,0x0                  cmp    rax,0x0
  jle    ..end                    je     ..skip     ; true: straight into the body
  cmp    rbx,0x0                  cmp    rbx,0x0
  jle    ..end                    jne    ..end
  nop        ; the body         ..skip:
..end:                            nop        ; the body
                                ..end:
```

## See also
- [[elseif|.elseif]], [[else|.else]], [[endif|.endif]]: the rest of the block
- [[while|.while]], [[repeat|.repeat]], [[break|.break]]: loops use the same conditions
- [[proc.inc]]: the layer, and [[proc]] for argument and local names
- [[Condition Codes]], [[CMP]], [[TEST]], [[Jcc]]: the instructions underneath
- [[Recipe - Structured Programs with proc]]
