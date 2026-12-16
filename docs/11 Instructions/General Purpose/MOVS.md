---
tags: [instruction, group/string]
aliases: [MOVSB, MOVSW, MOVSQ]
---
# MOVS

Copy one element from `[rsi]` to `[rdi]`, then step both pointers by the element size (up if DF = 0, down if DF = 1). With a [[REP]] prefix it copies `rcx` elements: the x86 `memcpy`.

**Forms:** `movsb` (`A4`, byte) · `movsw` (`66 A5`) · `movsd` (`A5`, dword) · `movsq` (`48 A5`) · **Extension:** base

## Operation
```text
size = 1, 2, 4 or 8
mem[rdi] = mem[rsi]               ; size bytes
if DF == 0: rsi += size; rdi += size
else:       rsi -= size; rdi -= size
```
With `rep`: repeat while `rcx` != 0, decrementing `rcx` each time (see [[REP]]).

## Flags
Not affected.

## Examples
```nasm
    lea rsi, [src]          ; src = "hello world"
    lea rdi, [dst]          ; dst = 16 dots
    mov ecx, 5
    rep movsb               ; copy 5 bytes
    ; rcx = 0, rsi = src+5, rdi = dst+5
```
Checked on this machine: `dst` becomes `hello...........`, `rcx` is 0 and `rdi` advanced by 5. A complete program is in [[REP]].

Copy a buffer whose size is a multiple of 8, a qword at a time:
```nasm
    mov rcx, rdx
    shr rcx, 3              ; number of qwords
    rep movsq
```

## Notes
- **The `movsd` name clash.** Without operands, `movsd` is this string instruction (copy a dword, `A5`). With operands (`movsd xmm0, xmm1`, `movsd xmm0, [x]`) it is the SSE2 scalar-double move, a different instruction. NASM tells them apart by the operands. The vault's [[MOVSD]] note is the SSE one; the string form is documented here.
- **Which size?** On CPUs with ERMS ("Enhanced REP MOVSB", CPUID leaf 7 EBX bit 9; this Ryzen has it, and FSRM for short copies) `rep movsb` is as fast as `rep movsq` and handles any length, so it is the simplest good `memcpy`. See [[REP#Fast strings]].
- **Overlap.** A forward copy where the destination starts inside the source overwrites bytes before they are read. Copy backwards with `std` (see [[CLD]]) or use a temporary buffer.
- **Segments.** The source can take a segment override (`fs movsb`); the destination is always `es:rdi`. In 64-bit Linux both are flat, so this does not matter.
- `rsi`/`rdi` are the first two argument registers of the C ABI: save them if you still need the arguments. See [[Registers and Calling Conventions]].

## See also
- [[REP]]: the prefix, termination, speed
- [[STOS]]: fill memory
- [[LODS]], [[CMPS]], [[SCAS]]
- [[CLD]]: the direction flag
- [[MOVSD]]: the unrelated SSE instruction
