---
tags: [instruction, group/arithmetic]
---
# IMUL

Signed multiply. Unlike [[MUL]] it has three forms; the two- and three-operand forms are the everyday "multiply two numbers" instruction.

**Forms:**
- one operand: `imul r/m8/16/32/64`: like [[MUL]], double-width signed product in `ax`, `dx:ax`, `edx:eax` or `rdx:rax`
- two operands: `imul r16/32/64, r/m`: `reg := reg * r/m`, truncated to the register size
- three operands: `imul r16/32/64, r/m, imm8/imm32`: `reg := r/m * imm` (immediate sign-extended)

There is no two- or three-operand form for 8-bit registers. **Extension:** base

## Operation
```text
one operand, 64-bit:  rdx:rax := rax * SRC                  (signed 128-bit product)
                      CF := OF := (rdx:rax != SignExtend(rax))
two operands:         TEMP := DEST * SRC  (full precision); DEST := low bits of TEMP
                      CF := OF := (TEMP does not fit in DEST as a signed number)
three operands:       TEMP := SRC * SignExtend(imm); DEST := low bits of TEMP
                      CF := OF := (TEMP does not fit)
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| 1 if the signed result did not fit (was truncated) | same as CF | undefined | undefined | undefined | undefined |

## Examples
```nasm
    mov rax, -6
    mov rcx, 7
    imul rcx                  ; one operand: rdx:rax = -42: rax = -42, rdx = -1 (sign), CF=OF=0

    mov rax, -6
    imul rax, rcx             ; two operands: rax = -42, rdx untouched

    imul rax, rcx, -3         ; three operands: rax = 7 * -3 = -21

    mov rax, 0x4000000000000000
    imul rax, rax, 2          ; rax = 0x8000000000000000, CF=OF=1 (signed overflow)

    imul rax, [buf], 10       ; memory source allowed; rax = [buf] * 10

    mov al, -2
    mov cl, 100
    imul cl                   ; ax = -200 = 0xff38, CF=OF=1 (does not fit in al)
```
All results checked in gdb.

## Notes
- **Signed or unsigned does not matter for the low half.** The truncated product is the same bits either way, so the two/three-operand forms are correct for C `a * b` on `int`, `unsigned`, `long` and `unsigned long`. Only the overflow flags (and the high half of the one-operand form) differ between `imul` and [[MUL]].
- **Multiplying by a constant:** `imul rax, rcx, 10` is one instruction, about 3 cycles latency on current CPUs. For 2, 3, 4, 5, 8, 9 a single [[LEA]] or [[SHL]] is faster; compilers mix them (x*10 = `lea rax, [rcx+rcx*4]` / `add rax, rax`). `nk_parse_udec` (behind [[parse_udec]]) uses `imul rax, rax, 10` per digit.
- **Overflow check:** `imul rax, rcx` / `jo .overflow` detects signed overflow, which C leaves undefined. `__builtin_mul_overflow()` compiles to this.
- The immediate is at most 32 bits, sign-extended: `imul rax, rax, 0x80000000` is out of range.
- The one-operand form clobbers `rdx` like [[MUL]].

## See also
- [[MUL]], [[IDIV]], [[LEA]], [[SHL]], [[MULX]]
- [[Flags Register]]
