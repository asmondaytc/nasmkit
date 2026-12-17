---
tags: [instruction, group/sse-integer]
aliases: [MOVMSKPS, MOVMSKPD]
---
# PMOVMSKB

Gather the top (sign) bit of each byte of an `xmm` register into the low 16 bits of a general-purpose register. `movmskps` does the same for the 4 float lanes (4 bits), `movmskpd` for the 2 double lanes (2 bits). It is the bridge from a SIMD compare mask to an ordinary branch or bit scan, and the heart of SSE string functions.

**Forms:** `pmovmskb r32, xmm` · `movmskps r32, xmm` · `movmskpd r32, xmm` (NASM 3.01 also accepts `movmskps/pd r64, xmm`, but rejects `pmovmskb rax, xmm0`: use `eax`, which zero-extends anyway) · VEX: `vpmovmskb r32, ymm` (AVX2: 32 bits), `vmovmskps r32, ymm` (8 bits), `vmovmskpd r32, ymm` (4 bits) · **Extension:** SSE2 (`movmskps`: SSE)

## Operation
```text
pmovmskb r32, xmm:  for i in 0..15:  r32[i] := xmm.byte[i][7];   r32[31:16] := 0
movmskps r32, xmm:  for i in 0..3:   r32[i] := xmm.dword[i][31]; other bits 0
movmskpd r32, xmm:  for i in 0..1:   r32[i] := xmm.qword[i][63]; other bits 0
(the 32-bit write zeroes bits 63:32 of the 64-bit register, as usual)
```
Only register operands: no memory form.

## Flags
Not affected. Follow with `test`, `bsf`/[[TZCNT]], [[POPCNT]].

## Examples
After a byte compare, `pmovmskb` gives one bit per matching byte:
```nasm
    pcmpeqb xmm1, xmm0          ; 0xFF where bytes match
    pmovmskb eax, xmm1          ; bit i set <=> byte i matched
    test eax, eax
    jz .none                    ; no match in these 16 bytes
    bsf eax, eax                ; index of the first match
```

### An SSE2 strlen, tested against libc

```nasm
; sse_strlen.asm - an SSE2 strlen, checked against the C library's strlen
%include "ccall.inc"
extern printf, strlen, mmap, mprotect

PAGE equ 4096

section .rodata
cstr fmt_ok,  "%ld strings checked, all lengths match libc strlen", 10
cstr fmt_bad, "MISMATCH at offset %ld: sse2_strlen=%ld libc=%ld", 10

section .text

; sse2_strlen(rdi = const char *s) -> rax = length
;   Reads 16 aligned bytes at a time. An aligned 16-byte load never crosses
;   a page boundary, so it cannot fault even if it reads past the NUL.
sse2_strlen:
    mov rax, rdi
    and rax, -16                    ; rax = s rounded down to 16
    mov ecx, edi
    and ecx, 15                     ; ecx = bytes before s in that block
    pxor xmm0, xmm0                 ; 16 zero bytes to compare with
    movdqa xmm1, [rax]              ; first block (aligned)
    pcmpeqb xmm1, xmm0              ; 0xFF where a byte is 0
    pmovmskb edx, xmm1              ; one bit per byte
    shr edx, cl                     ; drop the bytes before s
    test edx, edx
    jnz .found_first
.next:
    add rax, 16
    movdqa xmm1, [rax]
    pcmpeqb xmm1, xmm0
    pmovmskb edx, xmm1
    test edx, edx
    jz .next
    bsf edx, edx                    ; index of the first zero byte
    add rax, rdx
    sub rax, rdi                    ; length = address of NUL - s
    ret
.found_first:
    bsf eax, edx                    ; already relative to s
    ret

global main
cfunc main
    ; two pages: fill the first with 'x', make the second inaccessible
    ccall mmap, 0, 2*PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0
    mov r12, rax                    ; r12 = buffer
    lea rsi, [r12 + PAGE]
    ccall mprotect, rsi, PAGE, PROT_NONE
    mov rdi, r12
    mov al, 'x'
    mov ecx, PAGE
    rep stosb
    mov byte [r12 + PAGE - 1], 0    ; the last byte of page 1 is the NUL

    xor r13d, r13d                  ; r13 = number of checks
    xor r14d, r14d                  ; r14 = start offset in the page
.outer:                             ; every start offset: lengths 4095..0
    xor r15d, r15d                  ; r15 = position of an extra NUL, 0..63
.inner:
    lea rbx, [r12 + r14]
    add rbx, r15                    ; put a NUL 0..63 bytes after the start
    lea rax, [r12 + PAGE - 1]
    cmp rbx, rax
    ja .skip
    mov byte [rbx], 0
    lea rdi, [r12 + r14]
    call sse2_strlen
    push rax                        ; save our answer
    lea rdi, [r12 + r14]
    ccall strlen, rdi               ; libc's answer in rax
    pop rcx
    cmp rax, rcx
    jne .bad
    mov byte [rbx], 'x'
    mov byte [r12 + PAGE - 1], 0
    inc r13
.skip:
    inc r15
    cmp r15, 64
    jb .inner
    inc r14
    cmp r14, PAGE
    jb .outer
    ccall printf, fmt_ok, r13
    xor eax, eax
    jmp .done
.bad:
    ccall printf, fmt_bad, r14, rcx, rax
    mov eax, 1
.done:
cret
```
```text
260128 strings checked, all lengths match libc strlen
```

How `sse2_strlen` works:

1. **Align down.** `rax = s & -16` is the 16-byte block containing the first byte. Aligned loads (`movdqa`) never cross a page boundary, so reading a whole block can never touch an unmapped page, even when the string ends at the last byte of its page. An unaligned `movdqu [s]` could cross into the next page and crash.
2. **Compare with zero.** `pcmpeqb` against a zero register marks NUL bytes; `pmovmskb` turns them into 16 bits.
3. **Ignore bytes before `s`.** The first block may start up to 15 bytes before `s`; `shr edx, cl` (with `cl = s & 15`) discards their bits, so a NUL there is not seen.
4. **Find the first NUL.** `bsf` gives the bit index = byte index. In the first block it is already relative to `s`; later, `rax + index - s` is the length.

The test makes the strongest case: a buffer whose second page is `PROT_NONE`, strings starting at every offset of the first page and ending (with the NUL) at 0–63 bytes from the start, including the very last byte before the protected page. Every result is compared with glibc's `strlen`. A deliberately broken version (without `shr edx, cl`) fails immediately: `MISMATCH at offset 1: sse2_strlen=1 libc=0`.

`bsf` could be replaced by `tzcnt` ([[TZCNT]]); with AVX2, `vpcmpeqb ymm` + `vpmovmskb` scans 32 bytes per step (align to 32). glibc's own `strlen` uses the same ideas with AVX2 or EVEX.

### movmskpd and movmskps

```nasm
    movmskpd eax, xmm0          ; bit 0 = sign of lane 0, bit 1 = sign of lane 1
    test eax, 1
    jnz .negative               ; also true for -0.0 and negative NaN

    cmpltps xmm1, xmm2          ; four float compares
    movmskps eax, xmm1          ; 4 bits
    cmp eax, 0xF
    je .all_less
```
Checked: for `{1.0, 2.0}` `movmskpd` gives 0; after `cmpltps` of `{1,2,3,4}` against `{4,2,3,1}`, `movmskps` gives 1.

## Notes
- The bits come from bit 7 of each byte, so the source need not be a compare result: `pmovmskb` on raw data extracts the sign bits of the bytes (for example, "is any byte ≥ 0x80", a non-ASCII test).
- The upper bits of the destination are zeroed, so `pmovmskb eax, xmm0` followed by `cmp eax, 0xFFFF` tests "all 16 lanes true".
- Latency is a few cycles (crossing from the vector to the integer side). In a scanning loop combine several compares with `por`/`pminub` and do one `pmovmskb` per 32 or 64 bytes.

## See also
- [[PCMPEQB]], [[PXOR]], [[MOVDQA]]
- [[BSF]], [[TZCNT]], [[POPCNT]]
- [[SSE Integer Instructions]]
- [[strlen]]: nasmkit's own string length macro, which uses this same SSE2 method
- [[Strings - Length vs NUL-terminated]]
