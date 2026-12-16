---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# mem_rchr

Find the **last** copy of one byte in a block of memory: `rax` = its address, or 0 (C's `memrchr`). The search starts at the end, so the time depends on how far from the end the byte is, not on the block's length.

## Syntax
```nasm
mem_rchr BUF, LEN, BYTE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | address of the memory to search | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |
| `BYTE` | the byte to look for (only the low 8 bits count) | immediate, register, `qword [mem]` |

## Result
- `rax` = the address of the last byte equal to `BYTE` in `BUF[0 .. LEN-1]`, or 0 if there is none (also when `LEN` = 0).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags, and the vector registers `xmm0`, `xmm1` (`ymm0`, `ymm1`)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Taking a path apart when only its length is known (no NUL after it): the last `/` ends the folder, and the last `.` *in the name* starts the extension. Searching only the name keeps the dot of `2024.backup` out.

```nasm
; mem_rchr.asm - the folder, name and extension of a path given by its length
%include "str.inc"
%include "fmt.inc"

section .data
path:   db "/home/you/photos/2024.backup/IMG_0412.jpg and more text"
PATHLEN equ 41                          ; only the path: no NUL after it

section .text
global _start
_start:
    mem_rchr path, PATHLEN, '/'         ; the last slash
    mov rbx, rax
    lea r12, [rax + 1]                  ; the name starts after it
    mov rax, rbx
    sub rax, path
    print "folder:    %S\n", path, rax
    lea r13, [path + PATHLEN]
    sub r13, r12                        ; length of the name
    print "name:      %S\n", r12, r13
    mem_rchr r12, r13, '.'              ; the last dot in the name only, not
    .if rax != 0                        ; the one in "2024.backup"
        lea rcx, [path + PATHLEN]
        sub rcx, rax
        print "extension: %S\n", rax, rcx
    .endif
    sys_exit 0
```
```text
folder:    /home/you/photos/2024.backup
name:      IMG_0412.jpg
extension: .jpg
```

## Notes
- **The end of something:** the last `/` of a path, the last newline of a buffer (where the incomplete line starts), the last separator of a record.
- For NUL-terminated paths, [[path_base]] and [[path_ext]] do this job; `mem_rchr` is for pieces of text with a length.
- Like [[mem_chr]] it never reads outside the block.

## Under the hood
```nasm
    ; rdi = BUF, rsi = LEN, rdx = BYTE
    call nk_mem_rchr                    ; lib/memfind.asm
```
[[nk_mem_rchr]] is [[mem_chr]] run backwards: it compares the last 32 bytes (`vpcmpeqb` with the byte in every lane, then `vpmovmskb`), then the 32 before them, and so on; the highest set bit of the mask (`bsr`) is the last copy in that block. The first few bytes of the block, fewer than 32, are compared one by one from the end. SSE2: 16 bytes per step.

## See also
- [[mem_chr]], [[mem_count]], [[path_base]], [[path_ext]]
- [[str.inc]]
