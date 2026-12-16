---
tags: [instruction, group/arithmetic]
---
# ADC

Add with carry: add the source **and the carry flag** to the destination. Used to add numbers wider than one register, one 64-bit "limb" at a time.

**Forms:** same as [[ADD]]: `adc r/m, r` · `adc r, r/m` · `adc r/m, imm8/imm32` (sign-extended) · `adc al/ax/eax/rax, imm` · sizes 8/16/32/64 · **Extension:** base

## Operation
```text
DEST := DEST + SRC + CF
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| carry out (unsigned overflow of the whole sum) | signed overflow | top bit | result = 0 | carry out of bit 3 | parity of low byte |

## Examples
```nasm
    ; 128-bit add: rdx:rax += 1
    mov rax, -1               ; low limb  = 0xffffffffffffffff
    mov rdx, 0                ; high limb = 0
    add rax, 1                ; rax = 0, CF = 1
    adc rdx, 0                ; rdx = 0 + 0 + 1 = 1   -> rdx:rax = 2^64

    ; 128-bit add of two numbers in memory: [a] += [b]
    mov rax, [b]
    add [a], rax
    mov rax, [b+8]
    adc [a+8], rax

    ; turn CF into 0/1 in a register
    xor ecx, ecx              ; careful: xor clears CF! do this BEFORE the add
    ; ... add ...
    adc ecx, 0                ; ecx = CF
```

## Notes
- **Keep CF alive between `add` and `adc`.** Anything that writes CF in between (another `add`, `cmp`, `xor`, `test`, shifts) breaks the chain. [[INC]], [[DEC]], [[LEA]], [[MOV]] and `loop`-style counters do not write CF, so they can be used for loop bookkeeping inside a multi-word addition loop.
- Start a chain with `add`, or clear CF with [[CLC]] and use `adc` throughout.
- To run two independent carry chains interleaved, see [[ADCX]] / `adox`.
- In C there is no operator; `__builtin_addcll()` / `_addcarry_u64()` compile to `adc`. `unsigned __int128` addition compiles to `add` + `adc`.

## See also
- [[ADD]], [[SBB]], [[ADCX]], [[CLC]], [[MUL]] (128-bit products)
- [[Flags Register]]
