---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_search

Find the first match of a regular expression in a buffer: `rax` = 1 and the match's start and end, or 0.

## Syntax
```nasm
regex_search H, BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | a handle from [[regex_compile]] | label, register, `qword [mem]` |
| `BUF` | the text (any bytes, also NUL; it need not end with a NUL) | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |

## Result
- `rax` = 1: found; `rdx` = offset of the match's first byte, `rcx` = offset just after its last byte (both from `BUF`; the length is `rcx - rdx`, 0 for an empty match).
- `rax` = 0: no match (`rdx`, `rcx` undefined).
- `rax` = `-ENOMEM`: a very big pattern found no memory for its work area.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7 (`ymm0`–`ymm7` on AVX2: the searches [[mem_find]] and [[mem_chr]]), flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_search.asm - find the first date in a text
%include "regex.inc"
%include "fmt.inc"

cstr text, "Invoice 4711, sent 2026-12-01, paid 2026-12-15."

section .text
global _start
_start:
    regex_compile "\d{4}-\d\d-\d\d", 0
    mov rbx, rax                        ; (a fixed pattern: cannot fail)
    strlen text
    regex_search rbx, text, rax
    .if rax == 1
        mov r12, rdx                    ; start
        mov r13, rcx                    ; end
        lea r14, [text + r12]
        mov rcx, r13
        sub rcx, r12
        print "first date: %S (bytes %d to %d)\n", r14, rcx, r12, r13
    .else
        print "no date\n"
    .endif
    regex_free rbx
    sys_exit 0
```
```text
first date: 2026-12-01 (bytes 19 to 29)
```

## Notes
- Leftmost-first, as in Python: the match starting earliest; among those, the one the pattern prefers (`a|ab` on `ab` gives `a`). See [[regex.inc#How a match is chosen]].
- `^` is offset 0 and `$` is offset `LEN`, or `LEN - 1` when the last byte is a `\n` (as in Python; with `REGEX_MULTILINE` also the places next to a `\n`). `\Z` is only `LEN`.
- For the groups' text use [[regex_exec]]; to find the next match, [[regex_search_from]]; to find matching lines, [[regex_find_line]] (faster).
- Time grows linearly with `LEN`, whatever the pattern.

## Under the hood
[[nk_regex_search]] = [[nk_regex_search_from]] with `FROM` = 0: the required text is looked for first ([[mem_find]]); if the pattern is only that text, its place is the answer; else the Pike VM runs with two capture slots.

## See also
- [[regex_search_from]], [[regex_exec]], [[regex_find_line]]
- [[mem_find]] (a fixed string)
- [[regex.inc]]
