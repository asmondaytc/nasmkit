---
tags: [macro, layer/simd]
layer: "[[simd.inc]]"
---
# cpu_name

The name of a `CPU_` feature as a NUL-terminated string, for messages: `"AVX2"`, `"SSE4.2"`, `"AVX-512F"`.

## Syntax
```nasm
cpu_name FEATURE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FEATURE` | a `CPU_` constant of [[simd.inc]] | constant, register, `qword [mem]` |

## Result
- `rax` = address of the name (read-only), or of `"?"` for a number that is not a feature.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, all `xmm`/`ymm` registers

## Example
```nasm
; cpu_name.asm - pick a version at start-up and report which one
%include "simd.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mov rbx, CPU_SSE2                   ; always there
    cpu_has CPU_AVX2
    .if rax == 1
        mov rbx, CPU_AVX2
    .endif
    cpu_name rbx
    print "using the %s version\n", rax
    cpu_name 999                        ; not a feature number
    print "unknown: %s\n", rax
    sys_exit 0
```
```text
using the AVX2 version
unknown: ?
```
(On a CPU without AVX2: `using the SSE2 version`.)

## Notes
- It does not ask the CPU anything: it only looks the number up in a table.

## Under the hood
[[nk_cpu_name]] scans a table of (number, name) pairs in `lib/simd.asm`.

## See also
- [[cpu_has]], [[cpu_require]]
- [[simd.inc]]
