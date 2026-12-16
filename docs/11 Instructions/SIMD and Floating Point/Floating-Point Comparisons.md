---
tags: [instruction, simd, floating-point, family]
---
# Floating-Point Comparisons

There are two ways to compare floating-point values. `comisd`/`ucomisd` compare one pair and set `rflags`, so you can branch with a [[Jcc]]. `cmpsd`/`cmppd` (and the `ss`/`ps` versions) write a **mask**, all ones or all zeros in each lane, which you combine with logic instructions to select values without branching.

## The instructions

| Instruction | Operands | Does | Ext. |
|---|---|---|---|
| `comisd` / `comiss` | `xmm, xmm/m64` (`m32`) | ordered compare of lane 0, set ZF PF CF; **IE on any NaN** | SSE2 / SSE |
| `ucomisd` / `ucomiss` | `xmm, xmm/m64` (`m32`) | unordered compare of lane 0, set ZF PF CF; IE only on signaling NaN | SSE2 / SSE |
| `cmpsd` / `cmpss` | `xmm, xmm/m, imm8` | compare lane 0, write mask to lane 0 | SSE2 / SSE |
| `cmppd` / `cmpps` | `xmm, xmm/m128, imm8` | compare every lane, write masks | SSE2 / SSE |
| `cmpeqsd`, `cmpltpd`, … | `xmm, xmm/m` | NASM pseudo-ops for `cmp…` with the predicate in the name | NASM |
| `vcmpsd`, `vcmppd`, … | `xmm, xmm, xmm/m, imm8` | VEX forms, 32 predicates | AVX |
| `minsd`, `maxsd`, `minpd`, … | `xmm, xmm/m` | minimum / maximum | SSE2 |
| `movmskpd` / `movmskps` | `r32, xmm` | sign bit of each lane → bits of a general register | SSE2 / SSE |
| `ptest`, `vtestps`, `vtestpd` | `xmm, xmm/m` | AND / ANDN test, set ZF and CF | SSE4.1 / AVX |

`comisd`/`ucomisd` are described in full in [[COMISD]]. `minsd`/`maxsd` in [[MINSD]], `movmskpd` in [[PMOVMSKB]].

## comisd and ucomisd - flags and branches

`ucomisd a, b` compares as if the values were **unsigned integers**: it uses ZF and CF the way [[CMP]] does for unsigned numbers, and sets PF when the comparison is unordered (a NaN is involved). OF, SF and AF are cleared.

| Relation | ZF | PF | CF |
|---|---|---|---|
| `a > b` | 0 | 0 | 0 |
| `a < b` | 0 | 0 | 1 |
| `a == b` | 1 | 0 | 0 |
| unordered (either is NaN) | 1 | 1 | 1 |

So you branch with the **unsigned** condition codes ([[Condition Codes]]):

| You want | Use | Taken when | NaN (unordered) |
|---|---|---|---|
| `a > b` | `ja` | CF=0 and ZF=0 | not taken (correct) |
| `a >= b` | `jae` (= `jnc`) | CF=0 | not taken (correct) |
| `a < b` | `jb` (= `jc`) | CF=1 | **taken** |
| `a <= b` | `jbe` | CF=1 or ZF=1 | **taken** |
| `a == b` | `je` | ZF=1 | **taken** |
| `a != b` | `jne` | ZF=0 | not taken |
| either is NaN | `jp` | PF=1 | taken |
| neither is NaN | `jnp` | PF=0 | |

`jg`, `jl`, `jge`, `jle` test SF and OF, which `ucomisd` clears: they give wrong answers. Do not use them after a floating-point compare.

`jb`, `jbe` and `je` are taken for NaN. When NaN is possible and matters:

- Test for NaN first: `jp .nan`, then the normal branch.
- Or swap the operands so you can use `ja`/`jae`, which are false for NaN: `a < b` is `ucomisd b, a` + `ja`. This is what C compilers do.
- For `a == b` exactly: `jne .no` then `jp .no` (equal means ZF=1 **and** PF=0).

This program prints the flags and which jumps are taken for each case:

```nasm
; fcmp.asm - the flags ucomisd sets, and which jumps are taken
%include "ccall.inc"
extern printf

section .rodata
cstr hdr, "a     b      ZF PF CF   ja jae jb jbe je jne jp", 10
cstr fmt, "%-5s %-5s  %d  %d  %d    %d  %d   %d  %d   %d  %d   %d", 10
cstr fmt_ie, "MXCSR.IE after ucomisd(NaN) = %d, after comisd(NaN) = %d", 10
cstr s1, "1.0"
cstr s2, "2.0"
cstr sn, "NaN"
one:    dq 1.0
two:    dq 2.0
nan:    dq __?QNaN?__
; pairs of (a, b, name a, name b)
pairs:  dq one, two, s1, s2
        dq two, one, s2, s1
        dq two, two, s2, s2
        dq nan, one, sn, s1
        dq nan, nan, sn, sn
npairs  equ ($ - pairs) / 32

section .bss
csr:    resd 1
res:    resq 10

section .text
; bit N of flags (in r13) -> qword [res + 8*IDX]
%macro flagbit 2
    mov rax, r13
    shr rax, %1
    and eax, 1
    mov [res + 8*%2], rax
%endmacro
; condition -> qword [res + 8*IDX]
%macro cond 2
    push r13
    popf
    set%1 al
    movzx eax, al
    mov [res + 8*%2], rax
%endmacro

global main
cfunc main
    ccall printf, hdr
    lea r12, [pairs]
    mov r14, npairs
.loop:
    mov rax, [r12]
    movsd xmm0, [rax]
    mov rax, [r12 + 8]
    movsd xmm1, [rax]
    ucomisd xmm0, xmm1
    pushf
    pop r13                         ; r13 = rflags
    flagbit 6, 0                    ; ZF
    flagbit 2, 1                    ; PF
    flagbit 0, 2                    ; CF
    cond a, 3
    cond ae, 4
    cond b, 5
    cond be, 6
    cond e, 7
    cond ne, 8
    cond p, 9
    ; printf has 12 arguments: push the extra ones ourselves
    and rsp, -16
    sub rsp, 8                      ; 7 pushes + 8 = a multiple of 16
    push qword [res + 72]
    push qword [res + 64]
    push qword [res + 56]
    push qword [res + 48]
    push qword [res + 40]
    push qword [res + 32]
    push qword [res + 24]
    lea rdi, [fmt]
    mov rsi, [r12 + 16]
    mov rdx, [r12 + 24]
    mov rcx, [res]
    mov r8, [res + 8]
    mov r9, [res + 16]
    xor eax, eax
    call printf
    lea rsp, [rbp - 40]             ; back to where cfunc left rsp
    add r12, 32
    dec r14
    jnz .loop

    ; comisd signals invalid on a quiet NaN, ucomisd does not
    movsd xmm0, [nan]
    movsd xmm1, [one]
    ucomisd xmm0, xmm1
    stmxcsr [csr]
    mov ebx, [csr]
    and ebx, 1                      ; IE = bit 0
    comisd xmm0, xmm1
    stmxcsr [csr]
    mov r13d, [csr]
    and r13d, 1
    ccall printf, fmt_ie, rbx, r13
    xor eax, eax
cret
```
```text
a     b      ZF PF CF   ja jae jb jbe je jne jp
1.0   2.0    0  0  1    0  0   1  1   0  1   0
2.0   1.0    0  0  0    1  1   0  0   0  1   0
2.0   2.0    1  0  0    0  1   0  1   1  0   0
NaN   1.0    1  1  1    0  0   1  1   1  0   1
NaN   NaN    1  1  1    0  0   1  1   1  0   1
MXCSR.IE after ucomisd(NaN) = 0, after comisd(NaN) = 1
```

The program uses `setcc` ([[SETcc]]) after reloading the saved flags with `popf` to evaluate each condition. Calling `printf` with 13 arguments means pushing the 7 extra ones (in reverse order, with the stack aligned to 16 at the `call`) by hand, which [[ccall]] cannot do.

### comisd or ucomisd?

They differ only in exceptions. `comisd` raises the invalid-operation exception (MXCSR.IE) for **any** NaN operand, `ucomisd` only for a signaling NaN. With exceptions masked, the default, the only visible difference is the sticky IE flag, as the last line above shows. C uses `ucomisd` for `==`/`!=` and `comisd` for `<`, `>` (IEEE says ordered comparisons should signal). In assembly, `ucomisd` is the usual choice.

## cmpsd, cmppd - compare to a mask

`cmppd xmm1, xmm2/m128, imm8` compares each lane and sets it to all ones (`0xFFFFFFFFFFFFFFFF`) if the predicate is true, all zeros if false. `cmpsd` does lane 0 only and keeps the upper lane.

| imm8 | Predicate | NASM pseudo-op | True when | NaN gives |
|---|---|---|---|---|
| 0 | EQ | `cmpeqpd` | `a == b` | false |
| 1 | LT | `cmpltpd` | `a < b` | false |
| 2 | LE | `cmplepd` | `a <= b` | false |
| 3 | UNORD | `cmpunordpd` | either is NaN | true |
| 4 | NEQ | `cmpneqpd` | `a != b` | true |
| 5 | NLT | `cmpnltpd` | not `a < b` | true |
| 6 | NLE | `cmpnlepd` | not `a <= b` | true |
| 7 | ORD | `cmpordpd` | neither is NaN | false |

There is no GT or GE predicate in legacy SSE: swap the operands (`b < a`) or use NLE/NLT (which differ for NaN). The VEX forms (`vcmppd`) take imm8 0–31 with GT, GE, true, false, and signaling/quiet variants; NASM accepts names such as `vcmpgtpd` and `vcmpge_oqpd`.

Masks are used with the logic instructions ([[XORPS]]): `andpd` keeps lanes where the mask is set, `andnpd` the others, `orpd` combines. `blendvpd` (SSE4.1) selects in one instruction. Example: `x = (x < 0) ? 0 : x` for two doubles at once:

```nasm
    xorpd xmm1, xmm1        ; 0.0, 0.0
    cmpltpd xmm1, xmm0      ; mask: 0 < x   (all ones where x is positive)
    andpd xmm0, xmm1        ; keep x where positive, 0.0 elsewhere
```

`movmskpd eax, xmm1` turns the mask into bits 0 and 1 of `eax` for branching ("any lane true?" → `test eax, eax`).

### The cmpsd name clash

`cmpsd` is also the string instruction "compare string doublewords" ([[CMPS]]). NASM tells them apart by the operands: `cmpsd` with no operands is the string instruction, `cmpsd xmm0, xmm1, 1` is the SSE2 compare. Checked with objdump: `cmpsd` assembles to `a7` (`cmps dword [rsi], dword [rdi]`), `cmpsd xmm7, [d2], 1` to `f2 0f c2 …` (shown as `cmpltsd`). The same clash exists for [[MOVSD]].

## Floating-point compare idioms

| Task | Code |
|---|---|
| is `x` NaN? | `ucomisd xmm0, xmm0` + `jp .nan` |
| is `x` zero (either sign)? | `xorpd xmm1, xmm1` + `ucomisd xmm0, xmm1` + `je` (then `jp` for NaN) |
| sign bit set (includes −0.0, −NaN)? | `movmskpd eax, xmm0` + `test eax, 1` |
| clamp to `[lo, hi]` | `maxsd xmm0, [lo]` + `minsd xmm0, [hi]` (NaN becomes `lo`; see [[MINSD]]) |
| `abs(a - b) < eps` | `subsd`, `andpd` with `0x7FFF…` mask, `ucomisd xmm0, [eps]`, `jb` |

## See also
- [[if|.if]]: nasmkit's `f<` `f<=` `f>` `f>=` `f==` `f!=` conditions emit `ucomisd` and these jumps for you, with the NaN cases right
- [[COMISD]]: full reference for `comisd`/`ucomisd`
- [[MINSD]], [[PCMPEQB]] (integer compares), [[PMOVMSKB]]
- [[Condition Codes]], [[Flags Register]], [[Jcc]]
- [[Scalar Floating-Point Arithmetic#Special values]]
- [[Doubles and SSE Registers]]
