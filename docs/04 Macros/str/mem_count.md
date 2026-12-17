---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# mem_count

Count how many times a byte occurs in a block of memory. With `BYTE` = 10 it counts the lines of a text, like `wc -l`. SIMD: 128 bytes per step with AVX2.

## Syntax
```nasm
mem_count BUF, LEN, BYTE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | address of the memory to count in | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |
| `BYTE` | the byte to count (only the low 8 bits count) | immediate, register, `qword [mem]` |

## Result
- `rax` = the number of bytes in `BUF[0 .. LEN-1]` equal to `BYTE` (0 when `LEN` = 0).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags, and the vector registers `xmm0`–`xmm7` (`ymm0`–`ymm7`)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
`wcl` counts the lines of files like `wc -l`: [[read_file]] gives the data and its length in `rdx`, `mem_count` counts the newlines.

```nasm
; mem_count.asm - count the lines of files, like wc -l
;   wcl FILE...
%include "str.inc"
%include "file.inc"
%include "fmt.inc"
%include "args.inc"

section .text
global _start
_start:
    args_init
    xor r12d, r12d                      ; the total
    mov ebx, 1                          ; argument number
    .while rbx < qword [nk_argc]
        arg rbx
        mov r13, rax                    ; the file name
        read_file r13
        .if rax < 0
            mov r14, rax
            eprint "wcl: %s: ", r13
            mov rax, r14
            eprint_errno
            eprint "\n"
        .else
            mov r14, rax
            mem_count r14, rdx, 10      ; rdx = the file's size
            add r12, rax
            print "%8d %s\n", rax, r13
            free_file r14
        .endif
        inc rbx
    .endw
    print "%8d total\n", r12
    sys_exit 0
```
```text
$ wcl examples/hello.asm examples/cat.asm examples/wc.asm nosuch.txt
      25 examples/hello.asm
      80 examples/cat.asm
     154 examples/wc.asm
wcl: nosuch.txt: No such file or directory
     259 total
```

The same numbers as `wc -l`. Like `wc -l` it counts newline characters, so a last line without a newline at the end is not counted.

## Notes
- **Lines are newlines.** A text whose last line has no `10` after it has one line more than `mem_count` says; add 1 if the data is not empty and its last byte is not 10.
- **Fast:** with AVX2 it compares four 32-byte blocks per step and adds up the results in vector registers, so counting the lines of a file in memory is far quicker than reading it from disk.
- For a file larger than memory, count it in pieces: [[sys_read]] into a buffer, `mem_count` each piece, add up.
- To find where the bytes are rather than how many there are: [[mem_chr]] in a loop.

## Under the hood
```nasm
    ; rdi = BUF, rsi = LEN, rdx = BYTE
    call nk_mem_count                   ; lib/memfind.asm
```
[[nk_mem_count]] fills `ymm1` with the byte. `vpcmpeqb` gives −1 (0xFF) in each lane that matches, and subtracting that from a counter register adds 1 per match, in 32 byte-sized counters at once; four blocks are counted per step. A byte counter overflows after 255, so after at most 252 blocks (63 steps) the counters are added up into 64-bit sums with `vpsadbw` (sum of absolute differences against zero) and cleared. The rest is counted 32 bytes at a time with `vpmovmskb` and `popcnt`, then byte by byte. The SSE2 code counts the bits of each 16-byte mask.

## See also
- [[mem_chr]], [[read_file]], [[next_line]]
- [[str.inc]]
