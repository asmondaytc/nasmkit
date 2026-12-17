---
tags: [macro, layer/simd]
layer: "[[simd.inc]]"
---
# cpu_has

Ask whether this CPU, and the operating system, support an instruction-set extension: `rax` = 1 or 0.

## Syntax
```nasm
cpu_has FEATURE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FEATURE` | which extension: a `CPU_` constant of [[simd.inc]] (`CPU_AVX2`, `CPU_SSE42`, `CPU_POPCNT`, …) | constant, register, `qword [mem]` |

## Result
- `rax` = 1 if the feature can be used, 0 if not. A number past the stored words (`(FEATURE >> 5) & 7` = 7, such as 999) gives 0; other numbers are not checked against the list and test whatever `cpuid` bit they name, so use the `CPU_` constants.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, all `xmm`/`ymm` registers

## Example
```nasm
; cpu_has.asm - which vector extensions may this program use?
%include "simd.inc"
%include "fmt.inc"

section .data
features: dq CPU_SSE2, CPU_SSE42, CPU_AVX, CPU_AVX2, CPU_FMA, CPU_AVX512F, CPU_POPCNT, CPU_BMI2
COUNT     equ ($ - features) / 8

section .text
global _start
_start:
    xor ebx, ebx
.next:
    cpu_name qword [features + rbx*8]
    mov r12, rax                        ; the name
    cpu_has qword [features + rbx*8]
    .if rax == 1
        print "%-9s yes\n", r12
    .else
        print "%-9s no\n", r12
    .endif
    inc ebx
    cmp ebx, COUNT
    jb .next
    sys_exit 0
```
```text
SSE2      yes
SSE4.2    yes
AVX       yes
AVX2      yes
FMA       yes
AVX-512F  no
POPCNT    yes
BMI2      yes
```
Output on a Ryzen 5 5600X (Zen 3): everything up to AVX2, no AVX-512.

## Notes
- For `CPU_AVX`, `CPU_AVX2`, `CPU_FMA`, `CPU_F16C` the answer is 1 only if the OS also saves the `ymm` registers (OSXSAVE and XCR0 bits 1 and 2); for the `CPU_AVX512…` features also XCR0 bits 5–7. That is the rule the instructions themselves follow: without the OS support they fault.
- The first call runs `cpuid` and `xgetbv` and remembers the result; later calls read memory only. Still, decide once at start-up rather than in a loop.
- `cpu_has CPU_SSE2` is always 1 on x86-64.
- The answers agree with the `flags` line of `/proc/cpuinfo` (checked by `tests/checks/simd.sh`; Linux calls LZCNT `abm`, SSE3 `pni`, SHA `sha_ni`).

## Under the hood
[[nk_cpu_has]] tests bit `FEATURE & 31` of stored word `(FEATURE >> 5) & 7`, then the OS-state flags for `FEATURE & 0x100` / `0x200`. See [[CPU Feature Detection]] for the bits.

## See also
- [[cpu_require]], [[cpu_name]]
- [[simd.inc]], [[CPUID]], [[XGETBV]]
