---
tags: [instruction, concept]
---
# Condition Codes

The `cc` in [[Jcc]], [[SETcc]] and [[CMOVcc]] is one of 16 conditions on the status flags. Each has one or more names; all names of a condition assemble to the same opcode. This is the complete table.

## The table
The meaning column assumes the flags came from `cmp a, b` (that is, from computing `a − b`). "C" shows the equivalent C expression, with `a` and `b` as signed (`long`) or unsigned (`unsigned long`) types.

| Code (opcode nibble) | Suffix and aliases | Flags tested | After `cmp a, b` | C equivalent |
|---|---|---|---|---|
| 0 | `o` | OF = 1 | signed overflow happened | `__builtin_sub_overflow` true |
| 1 | `no` | OF = 0 | no signed overflow | |
| 2 | `b`, `c`, `nae` | CF = 1 | a < b **unsigned** | `(unsigned) a < b` |
| 3 | `ae`, `nc`, `nb` | CF = 0 | a ≥ b unsigned | `(unsigned) a >= b` |
| 4 | `e`, `z` | ZF = 1 | a == b | `a == b` |
| 5 | `ne`, `nz` | ZF = 0 | a != b | `a != b` |
| 6 | `be`, `na` | CF = 1 or ZF = 1 | a ≤ b unsigned | `(unsigned) a <= b` |
| 7 | `a`, `nbe` | CF = 0 and ZF = 0 | a > b unsigned | `(unsigned) a > b` |
| 8 | `s` | SF = 1 | result negative | `a - b < 0` (wrapped) |
| 9 | `ns` | SF = 0 | result non-negative | `a - b >= 0` (wrapped) |
| A | `p`, `pe` | PF = 1 | low byte of result has even parity; after `comisd`: unordered (NaN) | |
| B | `np`, `po` | PF = 0 | odd parity; after `comisd`: ordered | |
| C | `l`, `nge` | SF ≠ OF | a < b **signed** | `(long) a < b` |
| D | `ge`, `nl` | SF = OF | a ≥ b signed | `(long) a >= b` |
| E | `le`, `ng` | ZF = 1 or SF ≠ OF | a ≤ b signed | `(long) a <= b` |
| F | `g`, `nle` | ZF = 0 and SF = OF | a > b signed | `(long) a > b` |

The opcode nibble is the low 4 bits of the opcode: `jcc rel8` = `70`+cc, `jcc rel32` = `0F 80`+cc, `setcc` = `0F 90`+cc, `cmovcc` = `0F 40`+cc. Each pair (0/1, 2/3, …) is a condition and its negation: the lowest bit inverts it.

Checked on this machine: for 9 pairs of 32-bit values (including 0, ±1, `0x7fffffff`, `-0x80000000`) all 16 `setcc` results matched a reference model of the flags and the C comparisons above.

## Signed or unsigned?
The single most important rule:

| Your values are | Use |
|---|---|
| unsigned integers, sizes, counts, addresses, characters | **b**elow / **a**bove: `jb`, `jbe`, `ja`, `jae` |
| signed integers | **l**ess / **g**reater: `jl`, `jle`, `jg`, `jge` |
| either, test for equality | `je` / `jne` |

Example where the two disagree, `cmp eax, 1` with `eax` = −1 (`0xFFFFFFFF`):
```nasm
    mov eax, -1
    cmp eax, 1
    setl bl                 ; bl = 1: -1 < 1 signed
    setb cl                 ; cl = 0: 0xFFFFFFFF is not below 1 unsigned
```

A useful trick: one unsigned compare checks `0 ≤ i < n` for a signed `i`, because negative values look huge:
```nasm
    cmp rdi, rcx            ; rcx = n
    jae .out_of_range       ; catches i < 0 and i >= n
```

## After other instructions
The names describe `cmp`, but the flags come from whatever ran last:

| After | Natural conditions |
|---|---|
| `test a, a` | `z`/`nz` (a == 0), `s`/`ns` (a < 0 signed), `le`/`g` work as "a ≤ 0"/"a > 0" (OF is 0) |
| `test a, mask` | `z`: none of the mask bits set; `nz`: some set |
| `add`, `sub` | `c`: unsigned overflow; `o`: signed overflow; `z`, `s`: result zero/negative |
| `bt` | `c`/`nc`: the bit was 1/0 |
| `comisd`/`ucomisd` | unsigned-style codes: `b`, `be`, `a`, `ae`, `e`; `p` = unordered. See [[COMISD]] |
| `dec` | `z`/`nz` for a counter (CF is unchanged, so do not use `b`/`a`) |

## Notes
- `jcxz`/`jecxz`/`jrcxz` and `loop`/`loope`/`loopne` look like condition codes but test `rcx`; see [[JRCXZ]], [[LOOP]].
- NASM accepts every alias. Disassemblers print one canonical form (objdump: `je`, `jne`, `jb`, `jae`, `jbe`, `ja`, `jl`, `jge`, `jle`, `jg`, `jp`, `jnp`), so `jc` in your source shows up as `jb`.
- The same 16 conditions appear in SSE/AVX compare predicates under different names; see [[Floating-Point Comparisons]].

## See also
- [[Flags Register]]
- [[Jcc]], [[SETcc]], [[CMOVcc]]
- [[CMP]], [[TEST]]
- [[x86-64 Instruction Set]]
- [[if|.if]]: nasmkit's condition operators and the jumps they produce
