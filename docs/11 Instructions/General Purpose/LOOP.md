---
tags: [instruction, group/control-flow]
aliases: [LOOPE, LOOPNE, LOOPZ, LOOPNZ]
---
# LOOP

Decrement `rcx` and jump if it is not zero, **without changing any flags**. `loope`/`loopz` and `loopne`/`loopnz` also require ZF to be 1 or 0.

**Forms:** `loop rel8` (`E2`) · `loope rel8` / `loopz` (`E1`) · `loopne rel8` / `loopnz` (`E0`) · **Extension:** base

## Operation
```text
rcx = rcx - 1                         ; flags NOT changed
loop:          jump if rcx != 0
loope/loopz:   jump if rcx != 0 and ZF == 1
loopne/loopnz: jump if rcx != 0 and ZF == 0
```
The counter is `rcx` in 64-bit code (`ecx` with an `a32` / `67h` prefix). The target must be within −128 … +127 bytes: there is no near form, and NASM reports `short jump is out of range` otherwise.

## Flags
Not affected. The ZF that `loope`/`loopne` test comes from the instruction before them, not from the decrement.

## Examples
```nasm
    xor eax, eax
    mov ecx, 3
    stc                     ; CF = 1
.l: inc rax                 ; inc does not touch CF either
    loop .l
    ; rax = 3, rcx = 0, CF still 1
```
Checked on this machine: after the loop `rax` = 3 and `setc` gives 1, so neither `inc` nor `loop` changed CF. That is the main reason to use `loop`: a multi-word addition with [[ADC]] needs the carry to survive the loop counter.

```nasm
    ; add two 4-qword (256-bit) numbers: [rdi] += [rsi]
    mov ecx, 4
    xor edx, edx            ; index; also clears CF
.add:
    mov rax, [rsi + rdx*8]
    adc [rdi + rdx*8], rax  ; uses and sets CF
    lea rdx, [rdx+1]        ; lea does not change flags
    loop .add               ; neither does loop
```
Checked with `a` = {−1, −1, 0, 5} and `b` = {1, 0, 0, 1} (least significant qword first): the result is {0, 0, 1, 6}, the carry rippling through two words.

## Notes
- **`rcx` = 0 on entry** means 2^64 iterations: `loop` decrements first, then tests. Guard with [[JRCXZ]] if the count can be zero.
- **Speed.** On Intel cores `loop` decodes into several micro-ops (Agner Fog's tables list 7 for Skylake) and is slower than `dec rcx` / `jnz`; AMD cores handle it better. Compilers do not emit it. Use it when you need the flags preserved; otherwise `dec`/`jnz` is the normal loop. See [[Instruction Performance Basics]].
- `dec` also preserves CF (but changes ZF, SF, OF…), so `dec rcx` / `jnz` is usually enough for an `adc` loop too. `loop` is the only form that preserves *all* flags.
- `loope`/`loopne` are for "search while equal" loops; [[REP]] with [[CMPS]]/[[SCAS]] does the same job in one instruction.

## See also
- [[JRCXZ]]: skip a loop when `rcx` is zero
- [[Jcc]], [[DEC]]
- [[ADC]]: the classic reason to keep CF
- [[REP]]: the counted string prefix, also driven by `rcx`
- [[Flags Register]]
