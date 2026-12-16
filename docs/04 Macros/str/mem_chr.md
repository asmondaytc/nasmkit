---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# mem_chr

Find the first copy of one byte in a block of memory: `rax` = its address, or 0 (C's `memchr`). Like [[str_chr]], but the block has a length instead of a terminating NUL, so it may contain zero bytes. SIMD: 32 bytes per step with AVX2, 16 with SSE2.

## Syntax
```nasm
mem_chr BUF, LEN, BYTE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | address of the memory to search | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |
| `BYTE` | the byte to look for (only the low 8 bits count): `10`, `':'`, `0` | immediate, register, `qword [mem]` |

## Result
- `rax` = the address of the first byte equal to `BYTE` in `BUF[0 .. LEN-1]`, or 0 if there is none (also when `LEN` = 0).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags, and the vector registers `xmm0`, `xmm1` (`ymm0`, `ymm1`)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Splitting text into lines without changing it and without a NUL at the end: find the next newline, take what is before it, go on after it. The last line has no newline, so 0 means "the rest is the line".

```nasm
; mem_chr.asm - split a block of text into lines (the last one has no newline)
%include "str.inc"
%include "fmt.inc"

section .data
text:   db "first line", 10, "second", 10, 10, "after an empty line"
TEXTLEN equ $ - text

section .text
global _start
_start:
    lea rbx, [text]                     ; the start of the current line
    lea r12, [text + TEXTLEN]           ; the end of the text
    xor r13d, r13d                      ; line number
    .while rbx < r12
        inc r13
        mov rcx, r12
        sub rcx, rbx                    ; bytes left
        mem_chr rbx, rcx, 10            ; the end of this line
        .if rax == 0
            mov rax, r12                ; no newline: the line ends with the text
        .endif
        mov r14, rax
        sub rax, rbx                    ; its length
        print "%d: [%S] %d bytes\n", r13, rbx, rax, rax
        lea rbx, [r14 + 1]              ; after the newline
    .endw
    sys_exit 0
```
```text
1: [first line] 10 bytes
2: [second] 6 bytes
3: [] 0 bytes
4: [after an empty line] 19 bytes
```

## Notes
- **Text in memory with a length** (a file from [[read_file]], a network buffer, a piece found by [[next_token]]): `mem_chr` stops at the length, never at a zero byte, and never reads past `LEN`. [[str_chr]] is for NUL-terminated strings.
- **A loop over every copy:** after a find at `rax`, search on from `rax + 1` with the length reduced accordingly, as in the example.
- **To count** a byte rather than find it, [[mem_count]] is faster than a loop of `mem_chr`; to find the **last** copy, [[mem_rchr]].
- A newline can be given as `10`; a character as `':'` (single quotes: a number, not an address).

## Under the hood
```nasm
    ; rdi = BUF, rsi = LEN, rdx = BYTE
    call nk_mem_chr                     ; lib/memfind.asm
```
[[nk_mem_chr]] fills a vector register with the byte in every lane (`vpbroadcastb`), then compares 32 bytes per step with `vpcmpeqb` and turns the result into a 32-bit mask with `vpmovmskb`; the first set bit (`bsf`) is the find. The last bytes, fewer than 32, are compared one by one, so nothing past the end is read. With SSE2 the same with 16 bytes (`pcmpeqb`, `pmovmskb`). See [[mem_find#Under the hood]] for how the AVX2 or SSE2 code is chosen.

## See also
- [[mem_rchr]], [[mem_count]], [[mem_find]], [[str_chr]]
- [[str.inc]]
