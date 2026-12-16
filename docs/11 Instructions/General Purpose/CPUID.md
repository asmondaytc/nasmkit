---
tags: [instruction, group/system]
---
# CPUID

CPU identification: put a *leaf* number in `eax` (and a *subleaf* in `ecx` for some leaves), execute `cpuid`, and read information about the processor from `eax`, `ebx`, `ecx` and `edx`: vendor, model, cache sizes, and above all which instruction-set extensions exist.

**Forms:** `cpuid` (`0F A2`) · **Extension:** base (every x86-64 CPU)

## Operation
```text
input:  eax = leaf, ecx = subleaf (only for leaves that have subleaves: 4, 7, 0xB, 0xD, ...)
output: eax, ebx, ecx, edx = leaf data      ; upper 32 bits of rax, rbx, rcx, rdx are zeroed
```
It is a **serialising** instruction: all earlier instructions complete before it, and it is slow (from about a hundred to a few hundred cycles; much more inside a virtual machine, where it traps to the hypervisor).

## Useful leaves
| Leaf (`eax`) | Subleaf (`ecx`) | Returns |
|---|---|---|
| `0` | – | `eax` = highest basic leaf; `ebx`,`edx`,`ecx` = vendor string ("GenuineIntel", "AuthenticAMD") |
| `1` | – | `eax` = family/model/stepping; `ecx`,`edx` = feature bits (SSE…SSE4.2, AVX, FMA, POPCNT, AES, RDRAND, CX16, MOVBE…) |
| `7` | `0` | `ebx`,`ecx`,`edx` = extended features (AVX2, BMI1, BMI2, ADX, ERMS, AVX-512*, SHA, RDSEED…) |
| `0xD` | `0`, `1` | XSAVE state sizes and features |
| `0x80000000` | – | `eax` = highest extended leaf |
| `0x80000001` | – | extended feature bits (LAHF64, LZCNT/ABM, PREFETCHW, RDTSCP, long mode) |
| `0x80000002`–`4` | – | the processor brand string, 48 bytes |

Check that a leaf exists (leaf 0 or `0x80000000` returns the maximum) before using it. The complete bit list for the features you are likely to test is in [[CPU Feature Detection]].

## Flags
Not affected.

## Examples
```nasm
; vendor.asm - print the CPU vendor string and the highest CPUID leaves
%include "io.inc"

section .bss
vendor: resb 12

section .text
global _start
_start:
    xor eax, eax                ; leaf 0: max basic leaf + vendor string
    cpuid
    mov [vendor], ebx           ; the string is in ebx, edx, ecx (that order)
    mov [vendor+4], edx
    mov [vendor+8], ecx
    mov r12d, eax               ; save: print macros clobber eax
    sys_write STDOUT, vendor, 12
    print_lit 10, "max basic leaf:    "
    print_hex r12
    mov eax, 0x80000000         ; max extended leaf
    cpuid
    mov r12d, eax
    print_lit 10, "max extended leaf: "
    print_hex r12
    print_nl
    sys_exit 0
```
Output on this machine (AMD Ryzen 5 5600X):
```text
AuthenticAMD
max basic leaf:    0x10
max extended leaf: 0x80000023
```

Test one feature bit: is AVX2 available (leaf 7, subleaf 0, `ebx` bit 5)?
```nasm
    mov eax, 7
    xor ecx, ecx            ; subleaf 0 - do not forget it
    cpuid
    bt ebx, 5               ; CF = AVX2
    jnc .no_avx2
```
For AVX you must **also** check that the OS saves the `ymm` registers (`XGETBV`); [[CPU Feature Detection]] has the full, working program.

## Notes
- **`cpuid` overwrites `rbx`**, which is callee-saved in the System V ABI. Push and pop it in any function that C code calls. It also destroys `rax`, `rcx`, `rdx`.
- **Set `ecx`** for leaves with subleaves. Leaf 7 with a leftover value in `ecx` returns another subleaf's data, or zeros.
- Call it once at start-up and cache the result; it is far too slow for an inner loop.
- The Linux kernel summarises the same bits in `/proc/cpuinfo` ("flags" line), which is the easiest way to check by hand: `grep -o 'avx2' /proc/cpuinfo | head -1`.
- Inside a virtual machine, the hypervisor decides what `cpuid` reports.

## See also
- [[CPU Feature Detection]]: the bit tables and a full program
- [[RDTSC]], [[MFENCE]]: other ways to order execution
- [[x86-64 Instruction Set]]
