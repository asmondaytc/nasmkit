---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# mem_find_nocase

Find the first copy of a byte sequence in a block of memory, treating ASCII upper and lower case letters as equal (`"content-length"` finds `"Content-Length"` and `"CONTENT-LENGTH"`). Otherwise exactly like [[mem_find]].

## Syntax
```nasm
mem_find_nocase BUF, LEN, NEEDLE, NLEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | address of the memory to search | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |
| `NEEDLE` | address of the bytes to look for, in any case | label, register, `qword [mem]`, `"literal"` |
| `NLEN` | the needle's length in bytes | register, immediate, `qword [mem]` |

## Result
- `rax` = the address in `BUF` where the first match starts, or 0 if there is none. `NLEN` = 0: `BUF`; `NLEN` > `LEN`: 0.
- The match is in `BUF` as it is: the case of the text found is not changed.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags, and the vector registers `xmm0`–`xmm7` (`ymm0`–`ymm7`)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
HTTP header names are case-insensitive: a server may send `Content-Length`, `content-length` or `CONTENT-length`. Searching for the name after a line break finds it at the start of a line, whatever its case; [[mem_find]] would miss it.

```nasm
; mem_find_nocase.asm - find an HTTP header whatever its case
%include "str.inc"
%include "fmt.inc"

section .data
reply:  db "HTTP/1.1 200 OK", 13, 10
        db "Server: demo", 13, 10
        db "CONTENT-length:   1234", 13, 10
        db 13, 10
        db "...the body..."
REPLYLEN equ $ - reply
want:   db 13, 10, "content-length:"    ; at the start of a line
WANTLEN equ $ - want

section .text
global _start
_start:
    mem_find reply, REPLYLEN, want, WANTLEN
    print "exact: %d\n", rax            ; 0: the case differs
    mem_find_nocase reply, REPLYLEN, want, WANTLEN
    .if rax == 0
        fail "no Content-Length header"
    .endif
    lea rbx, [rax + WANTLEN]            ; just after the colon
    lea r12, [rax + 2]
    sub r12, reply                      ; where the header line starts
    .while byte [rbx] == ' '
        inc rbx
    .endw
    parse_udec rbx
    print "ignoring case: line at offset %d, the body is %d bytes\n", r12, rax
    sys_exit 0
```
```text
exact: 0
ignoring case: line at offset 31, the body is 1234 bytes
```

## Notes
- **ASCII letters only:** `A`–`Z` equal `a`–`z`; every other byte must match exactly. Accented and other non-ASCII letters (`É`, `ß`, any UTF-8 sequence) are compared as bytes, so `"école"` does not find `"ÉCOLE"`.
- The needle can be written in either case: it is not changed, and no copy of it is made.
- Slower than [[mem_find]] (two compares for each of the needle's first and last byte, and a case-folding check of the candidates), but still 32 positions per step with AVX2.
- See [[mem_find]] for the loop that finds every match, and for the vector registers that are not kept.

## Under the hood
```nasm
    ; rdi = BUF, rsi = LEN, rdx = NEEDLE, rcx = NLEN
    call nk_mem_find_nocase             ; lib/memfind.asm
```
[[nk_mem_find_nocase]] is [[nk_mem_find]] with a flag. For the needle's first and last byte it fills four vector registers: each byte in both cases (the same byte twice if it is not a letter). At 32 positions at once, a position is a candidate if its first byte equals either case of the needle's first byte and the byte `NLEN − 1` further equals either case of its last (`vpcmpeqb`, `vpor`, `vpand`). Candidates are then compared byte by byte with ASCII letters folded to lower case (`or al, 32` for `A`–`Z`).

## See also
- [[mem_find]], [[str_lower]], [[str_upper]]
- [[str.inc]]
