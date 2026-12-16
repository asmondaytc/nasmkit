---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# mem_find

Find the first copy of a byte sequence (the needle) inside a block of memory: `rax` = its address, or 0. Like [[str_find]], but both are given by address and length, so they may contain any bytes, zeros included, and need no terminating NUL (C's `memmem`). Uses SIMD: AVX2 when the CPU has it, else SSE2.

## Syntax
```nasm
mem_find BUF, LEN, NEEDLE, NLEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | address of the memory to search | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |
| `NEEDLE` | address of the bytes to look for | label, register, `qword [mem]`, `"literal"` |
| `NLEN` | the needle's length in bytes | register, immediate, `qword [mem]` |

## Result
- `rax` = the address in `BUF` where the first copy of the `NLEN` bytes starts, or 0 if there is none.
- `NLEN` = 0: `rax` = `BUF` (an empty needle is found at the start). `NLEN` > `LEN`: 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags, and the vector registers `xmm0`–`xmm7` (`ymm0`–`ymm7`)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Every place a word occurs: search, then search again from just after the find. Going on one byte further finds overlapping copies too (`ana` at 1 and 3 in "banana"); going on by the needle's length does not.

```nasm
; mem_find.asm - every place a word occurs, with and without overlaps
%include "str.inc"
%include "fmt.inc"

section .data
text:    db "banana bandana cabana"     ; no NUL needed: we give the length
TEXTLEN  equ $ - text

section .text
global _start

; show(needle, nlen, step): print where needle occurs; after a find, go on
; `step` bytes further (1: overlapping copies count too; nlen: they do not)
proc show, needle, nlen, step
    uses rbx, r12
    print "%-5S step %d:", qword [needle], qword [nlen], qword [step]
    lea rbx, [text]                     ; where to search from
    lea r12, [text + TEXTLEN]           ; the end
    .while 1
        mov rax, r12
        sub rax, rbx                    ; bytes left
        mem_find rbx, rax, qword [needle], qword [nlen]
        .break rax == 0
        mov rbx, rax
        sub rax, text
        print " %d", rax                ; the offset in text
        add rbx, [step]
    .endw
    print "\n"
endproc

_start:
    invoke show, "ana", 3, 1
    invoke show, "ana", 3, 3
    invoke show, "band", 4, 4
    invoke show, "cab", 3, 3
    invoke show, "nab", 3, 3
    sys_exit 0
```
```text
ana   step 1: 1 3 11 18
ana   step 3: 1 11 18
band  step 4: 7
cab   step 3: 15
nab   step 3:
```

## Notes
- **Finding all copies** is a loop: search from `p` with `LEN` = end − `p`; after a find at `rax`, go on from `rax + 1` (overlapping) or `rax + NLEN` (not). Keep `p` and the end in rbx and r12–r15: the macro clobbers the others.
- **A string literal works for `NEEDLE`**, but its length must still be given: `mem_find rbx, r12, "ERROR", 5`.
- **Never reads outside the two blocks**, whatever their length and alignment, so a buffer that ends just before an unmapped page is safe (the tests check exactly that).
- **For NUL-terminated strings** [[str_find]] needs no lengths; for long data `mem_find` is much faster, as it looks at 32 positions (16 with SSE2) per step.
- To ignore the case of ASCII letters, use [[mem_find_nocase]]; to look for one byte, [[mem_chr]] (`mem_find` with `NLEN` = 1 goes there itself).
- The vector registers are **not** kept (the System V ABI does not keep any either). A program that holds values in `xmm` registers across a `mem_find` must save them. (The older [[mem_eq]] and [[str_chr]] save theirs.)

## Under the hood
```nasm
    ; rdi = BUF, rsi = LEN, rdx = NEEDLE, rcx = NLEN
    call nk_mem_find                    ; lib/memfind.asm
```
[[nk_mem_find]] uses the method of Wojciech Muła ("SIMD-friendly algorithms for substring searching"). It fills one vector register with the needle's first byte and one with its last. For 32 positions `i` at once it compares `BUF[i]` with the first byte and `BUF[i + NLEN − 1]` with the last (two unaligned loads, `vpcmpeqb`), ANDs the two results and turns them into a bit mask with `vpmovmskb`. Only where both bytes match (rare in ordinary data) is the whole needle compared, 8 bytes at a time. The last few positions, where 32 would not fit, are tried one by one, so nothing past the end is read. On the first call of any of these routines, [[cpu_has]] decides between the AVX2 code (32 bytes per step) and the SSE2 code (16); `vzeroupper` is executed before returning from AVX2 code.

## See also
- [[mem_find_nocase]], [[mem_chr]], [[mem_rchr]], [[mem_count]]
- [[str_find]], [[mem_eq]]
- [[str.inc]], [[simd.inc]], [[CPU Feature Detection]]
