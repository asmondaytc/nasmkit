---
tags: [instruction, group/atomic]
aliases: [CMPXCHG8B]
---
# CMPXCHG16B

Compare and exchange 16 bytes: compare `rdx:rax` with the 128-bit memory operand; if equal, store `rcx:rbx` there (ZF = 1), else load the memory into `rdx:rax` (ZF = 0). `cmpxchg8b` does the same with 8 bytes, `edx:eax` and `ecx:ebx`.

**Forms:** `cmpxchg16b m128` (`48 0F C7 /1`) · `cmpxchg8b m64` (`0F C7 /1`) · **Extension:** CMPXCHG16B needs CPUID leaf 1 ECX bit 13 (`CX16`; every x86-64 CPU since about 2006, required by x86-64-v2). CMPXCHG8B is in every x86-64 CPU.

## Operation
```text
cmpxchg16b m128:
    if rdx:rax == m128:  ZF = 1;  m128 = rcx:rbx
    else:                ZF = 0;  rdx:rax = m128
cmpxchg8b m64:
    if edx:eax == m64:   ZF = 1;  m64 = ecx:ebx
    else:                ZF = 0;  edx:eax = m64     (upper halves of rdx/rax are zeroed)
```
`rax`/`rbx` hold the **low** qword, `rdx`/`rcx` the **high** qword (little-endian: low qword at the lower address).

**The operand must be 16-byte aligned** for `cmpxchg16b`, with or without `lock`. A misaligned operand raises `#GP`, which Linux delivers as `SIGSEGV`.

## Flags
ZF = 1 if the exchange happened, else 0. CF, PF, AF, SF, OF are not affected.

## Examples
```nasm
section .data
align 16                    ; required
pair: dq 1, 2               ; low qword = 1, high qword = 2

section .text
    mov rax, 1              ; expected low
    mov rdx, 2              ; expected high
    mov rbx, 30             ; new low
    mov rcx, 40             ; new high
    lock cmpxchg16b [pair]  ; ZF = 1, pair = {30, 40}
```
Checked on this machine: ZF = 1 and `qword [pair+8]` = `0x28` (40).

The same code with `pair` at an address that is 8 mod 16 (the `align 16` placed before an 8-byte variable instead of before `pair`) died with **Segmentation fault** (exit status 139). So did `cmpxchg16b [rsp+1]`, with and without `lock`.

## Notes
- **Uses rbx.** `rbx` is callee-saved under the System V ABI: save and restore it in a function that uses `cmpxchg16b`.
- **Why 16 bytes?** To update a pointer and a counter (or two pointers) together, which avoids the ABA problem described in [[CMPXCHG]], and to implement 128-bit atomics.
- **Atomic 16-byte load:** there is no plain 16-byte atomic load in the base ISA. The classic way is `lock cmpxchg16b` with `rcx:rbx` = `rdx:rax` (it stores back what it read if equal, or loads it if not). It needs a writable location. (On CPUs with AVX, Intel and AMD have since documented aligned 16-byte SSE loads as atomic.)
- `cmpxchg8b` is the 32-bit-era instruction; in 64-bit code an 8-byte CAS is just `lock cmpxchg qword [m], r64`.
- `align 16` in `.data`/`.rodata` and `alignb 16` in `.bss` give the alignment; see [[Structures and Alignment]].

## See also
- [[CMPXCHG]], [[LOCK]]
- [[Structures and Alignment]]: `align 16`
- [[CPU Feature Detection]]: the CX16 bit
