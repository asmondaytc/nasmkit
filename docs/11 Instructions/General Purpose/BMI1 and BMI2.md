---
tags: [instruction, group/bit, family]
aliases: [ANDN, BEXTR, BLSI, BLSMSK, BLSR, BZHI, PDEP, PEXT, RORX, SARX, SHLX, SHRX, MULX]
---
# BMI1 and BMI2

The Bit Manipulation Instruction sets add three-operand, VEX-encoded bit operations to the general-purpose registers. Most take a separate destination (the sources are not destroyed), several set no flags at all, and the shifts take their count in any register instead of `cl`.

**Extension:** BMI1 (CPUID.(EAX=7,ECX=0):EBX bit 3) and BMI2 (same leaf, EBX bit 8). Both on this machine (Zen 3). Intel since Haswell (2013); AMD BMI1 since Piledriver, BMI2 since Excavator. Operand sizes 32 and 64 only.

## The instructions

| Mnemonic | Set | Operands | Operation | Flags |
|---|---|---|---|---|
| `andn` | BMI1 | `r, r, r/m` | `dest = ~src1 & src2` | SF, ZF from result; CF = OF = 0 |
| `bextr` | BMI1 | `r, r/m, r` | extract bit field: start = `src2[7:0]`, length = `src2[15:8]`; `dest = (src1 >> start) & ((1 << length) - 1)` | ZF from result; CF = OF = 0 |
| `blsi` | BMI1 | `r, r/m` | isolate lowest set bit: `dest = src & -src` | SF, ZF from result; CF = (src ≠ 0); OF = 0 |
| `blsmsk` | BMI1 | `r, r/m` | mask up to and including lowest set bit: `dest = src ^ (src - 1)` | SF from result; ZF = 0; CF = (src = 0); OF = 0 |
| `blsr` | BMI1 | `r, r/m` | clear lowest set bit: `dest = src & (src - 1)` | SF, ZF from result; CF = (src = 0); OF = 0 |
| `tzcnt` | BMI1 | `r, r/m` | count trailing zeros; see [[TZCNT]] | CF, ZF |
| `bzhi` | BMI2 | `r, r/m, r` | zero high bits from index `n = src2[7:0]`: `dest = src1 & ((1 << n) - 1)`; if n ≥ size, dest = src1 | SF, ZF from result; CF = (n > size - 1); OF = 0 |
| `pdep` | BMI2 | `r, r, r/m` | parallel bit deposit: scatter the low bits of src1 to the positions of the 1 bits in the mask src2 | none |
| `pext` | BMI2 | `r, r, r/m` | parallel bit extract: gather the bits of src1 selected by mask src2 into the low bits | none |
| `rorx` | BMI2 | `r, r/m, imm8` | rotate right by an immediate, separate destination | none |
| `sarx` | BMI2 | `r, r/m, r` | arithmetic shift right by `src2` (masked to 5/6 bits) | none |
| `shlx` | BMI2 | `r, r/m, r` | shift left by `src2` (masked) | none |
| `shrx` | BMI2 | `r, r/m, r` | logical shift right by `src2` (masked) | none |
| `mulx` | BMI2 | `hi, lo, r/m` | unsigned multiply `rdx` (or `edx`) by src: high half to the first operand, low half to the second | none |

AF and PF are undefined for the instructions that write flags. `lzcnt` belongs to the separate LZCNT/ABM extension: see [[LZCNT]].

Note the operand order of the shifts: `shlx dest, value, count`. The count register comes **last**, and the value can be memory.

## Examples
```nasm
    mov ecx, 0b1100
    mov edx, 0b1010
    andn eax, ecx, edx        ; eax = ~1100 & 1010 = 0b0010

    mov ecx, 0x12345678
    mov edx, 0x0804           ; length 8, start 4
    bextr eax, ecx, edx       ; eax = 0x67 (bits 4..11)

    mov ecx, 0b101000
    blsi eax, ecx             ; eax = 0b001000 = 8, CF = 1
    blsmsk eax, ecx           ; eax = 0b001111 = 15
    blsr eax, ecx             ; eax = 0b100000 = 32

    xor ecx, ecx
    blsr eax, ecx             ; eax = 0, ZF = 1, CF = 1 (source was zero)

    mov ecx, -1
    mov edx, 12
    bzhi eax, ecx, edx        ; eax = 0xfff (keep the low 12 bits)
    mov edx, 40
    bzhi eax, ecx, edx        ; index 40 ≥ 32: eax = 0xffffffff, CF = 1

    mov ecx, 0b101
    mov edx, 0xf0f0
    pdep eax, ecx, edx        ; bits 1,0,1 deposited at positions 4,5,6: eax = 0x50

    mov ecx, 0x12345678
    mov edx, 0xff00ff00
    pext eax, ecx, edx        ; bytes 1 and 3 gathered: eax = 0x1256

    stc
    mov ecx, 0x12345678
    rorx eax, ecx, 8          ; eax = 0x78123456, CF still 1

    mov ecx, -64
    mov edx, 4
    sarx eax, ecx, edx        ; eax = -4 (0xfffffffc)
    mov ecx, 1
    mov edx, 33
    shlx eax, ecx, edx        ; count 33 & 31 = 1: eax = 2
    mov rcx, -1
    mov edx, 60
    shrx rax, rcx, rdx        ; rax = 0xf

    mov rdx, 0x100000000
    mov rcx, 0x100000003
    mulx rax, rbx, rcx        ; rdx * rcx = 0x1_00000003_00000000: rax = 1 (high), rbx = 0x300000000 (low)
                              ; flags unchanged, rdx unchanged
```
Every result and flag above was checked in gdb on this machine.

## Notes
- **Why use them:** no flag writes (`shlx`, `rorx`, `mulx`, `pdep`, `pext`) means they do not create flag dependencies and can be scheduled freely; the separate destination saves `mov`s; `shlx`/`shrx`/`sarx` free you from the `cl`-only count of [[SHL]]/[[SHR]]/[[SAR]] and are a single micro-op on Intel (the `cl` forms are up to 3).
- **`mulx`** reads `rdx` implicitly and does not write it unless it is a destination. With both destinations the same register, it receives the high half. Combine with [[ADCX]]/`adox` for big-number multiplication.
- **`pdep`/`pext` speed:** fast (about 3 cycles) on Intel since Haswell and on AMD Zen 3 and later; on Zen 1 and Zen 2 they are microcoded and take tens to hundreds of cycles depending on the mask. Avoid them in code that must be fast on older AMD.
- **Idioms with BMI1:** `blsr` clears the lowest set bit (loop over set bits with [[TZCNT]] + `blsr`); `blsi` isolates it; `blsr` result zero means "x was a power of two or zero"; `andn` gives `a & ~b` without destroying `b`.
- `bzhi` is a fast way to keep the low `n` bits when `n` is a variable (`x & ((1 << n) - 1)` in C, but defined for n ≥ size).
- Always check [[CPUID]] before using them in code that might run on older CPUs; executing them on a CPU without BMI raises `#UD`, which Linux delivers as `SIGILL`. See [[CPU Feature Detection]].
- In C: compilers emit these with `-mbmi -mbmi2` or `-march=haswell` (or later); intrinsics are `_andn_u64`, `_bextr_u64`, `_blsr_u64`, `_bzhi_u64`, `_pdep_u64`, `_pext_u64`, `_mulx_u64`.

## See also
- [[TZCNT]], [[LZCNT]], [[POPCNT]], [[SHL]], [[SHR]], [[SAR]], [[ROR]], [[MUL]], [[ADCX]], [[AND]]
- [[CPU Feature Detection]], [[x86-64 Instruction Set]]
