---
tags: [instruction, group/arithmetic]
aliases: [ADOX]
---
# ADCX

Unsigned add with carry that touches **only one flag**: `adcx` uses and sets only CF, `adox` uses OF as its carry and sets only OF. Two independent carry chains can then run interleaved, which speeds up big-number multiplication (together with [[MULX]], which sets no flags at all).

**Forms:** `adcx r32/r64, r/m32/r/m64` · `adox r32/r64, r/m32/r/m64` · **Extension:** ADX (CPUID.(EAX=7,ECX=0):EBX bit 19). Available on this machine (Zen 3); Intel since Broadwell, AMD since Zen.

## Operation
```text
adcx: DEST := DEST + SRC + CF ;  CF := carry out
adox: DEST := DEST + SRC + OF ;  OF := carry out   (unsigned carry, despite the flag's name)
```

## Flags
| | CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|---|
| `adcx` | carry out | unchanged | unchanged | unchanged | unchanged | unchanged |
| `adox` | unchanged | carry out | unchanged | unchanged | unchanged | unchanged |

## Examples
```nasm
    stc                       ; CF = 1
    mov rax, -1
    mov edx, 0
    adcx rax, rdx             ; rax = 0xffffffffffffffff + 0 + 1 = 0, CF = 1 (carry out)
                              ; ZF is NOT set although the result is 0

    mov eax, 0x7fffffff
    add eax, 1                ; sets OF (and SF, AF, PF)
    mov rax, 1
    mov edx, 1
    adox rax, rdx             ; rax = 1 + 1 + OF = 3; OF cleared; SF, AF, PF from the add kept
```
Both checked in gdb.

## Notes
- Start the chains with flags cleared: `xor eax, eax` clears both CF and OF in one instruction.
- Only useful in multi-precision arithmetic (RSA, big integers); for ordinary code [[ADC]] is the same thing and works on every CPU.
- No immediate form and no 8/16-bit form.
- Check support with [[CPUID]] before using it in code that must run on older CPUs. See [[CPU Feature Detection]].
- In C: `_addcarryx_u64()`.

## See also
- [[ADC]], [[MULX]], [[BMI1 and BMI2]], [[Flags Register]]
