---
tags: [instruction, group/system]
---
# CRC32

Accumulate a CRC-32C checksum: combine the CRC in the destination register with 1, 2, 4 or 8 bytes of data. The polynomial is **CRC-32C (Castagnoli, 0x1EDC6F41)**, used by iSCSI, SCTP, ext4, Btrfs metadata and others. It is **not** the CRC-32 of zlib, gzip, PNG and Ethernet, which uses a different polynomial (0x04C11DB7) and gives different results.

**Forms:** `crc32 r32, r/m8` · `crc32 r32, r/m16` · `crc32 r32, r/m32` · `crc32 r64, r/m8` · `crc32 r64, r/m64` · **Extension:** SSE4.2 (CPUID 1 ECX bit 20)

## Operation
```text
crc  = low 32 bits of dest
crc  = CRC-32C update of crc with the source bytes (bit-reflected, as in the standard)
dest = crc                        ; r64 form: upper 32 bits of dest are zeroed
```
The instruction does **not** apply the usual initial value or final XOR; you do: start with `0xFFFFFFFF` and invert the result at the end.

## Flags
Not affected.

## Examples
The standard check value: CRC-32C of the ASCII string `123456789` is `0xE3069283`.

```nasm
; crc.asm - CRC-32C (Castagnoli) of "123456789" with the crc32 instruction
%include "io.inc"

section .rodata
data:     db "123456789"
data_len  equ $ - data

section .text
global _start
_start:
    mov eax, 0xFFFFFFFF         ; standard initial value
    lea rsi, [data]
    mov ecx, data_len
.qwords:                        ; 8 bytes per instruction while we can
    cmp rcx, 8
    jb  .bytes
    crc32 rax, qword [rsi]      ; 64-bit form: upper half of rax stays 0
    add rsi, 8
    sub rcx, 8
    jmp .qwords
.bytes:                         ; then the tail, one byte at a time
    test rcx, rcx
    jz  .done
    crc32 eax, byte [rsi]
    inc rsi
    dec rcx
    jmp .bytes
.done:
    not eax                     ; standard final XOR with 0xFFFFFFFF
    mov ebx, eax                ; print_lit clobbers rax
    print_lit "CRC-32C: "
    print_hex rbx, 8
    print_nl
    sys_exit 0
```
```text
CRC-32C: 0xe3069283
```
For comparison, the zlib CRC-32 of the same string is `0xcbf43926` (checked with Python's `zlib.crc32`). If you need that one, use a table-driven routine or `PCLMULQDQ` folding, not this instruction.

## Notes
- **Mixed widths give the same result**: processing 8 bytes with one `crc32 rax, qword` equals eight `crc32 eax, byte` steps, as the example shows (8 bytes as one qword + 1 byte).
- **Speed.** Latency is about 3 cycles with a throughput of one per cycle on recent Intel and AMD cores (Agner Fog's tables), so one dependency chain does about 8 bytes per 3 cycles; fast implementations run three independent streams and combine them.
- `crc32 r64, r/m32` and `crc32 r64, r/m16` do not exist. NASM accepts `crc32 rax, dword [rsi]` anyway and quietly encodes `crc32 eax, dword [rsi]`; the result is the same, because the 32-bit form zero-extends into `rax`.
- The operand size of the *source* selects the width: write `byte`, `word`, `dword` or `qword` for memory operands.

## See also
- [[CPU Feature Detection]]: the SSE4.2 bit
- [[SSE and SSE2 Overview]]
- [[Instruction Performance Basics]]: dependency chains
