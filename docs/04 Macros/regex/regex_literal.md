---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_literal

The plain text that every match of a pattern must contain, so a program can look for it first with [[mem_find]].

## Syntax
```nasm
regex_literal H
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | a handle from [[regex_compile]] | label, register, `qword [mem]` |

## Result
- `rax` = address of the text (inside the handle, not NUL-terminated), `rdx` = its length (up to 255), `rcx` = 1 if the pattern is exactly that text and nothing else.
- `rax` = 0, `rdx` = 0 if there is no such text (an alternative at the top, only classes ...).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_literal.asm - the text every match must contain
%include "regex.inc"
%include "fmt.inc"

section .data
patterns: dq p1, p2, p3, p4, p5, 0
p1: db "error", 0
p2: db "^\s*#\s*define\s+(\w+)", 0
p3: db "colou?r", 0
p4: db "(cat|dog)s?", 0
p5: db "x{3}y+", 0

section .text
global _start
_start:
    xor r12d, r12d
.next:
    mov rbx, [patterns + r12 * 8]
    test rbx, rbx
    jz .done
    regex_compile rbx, 0
    mov r13, rax
    regex_literal r13
    .if rax == 0
        print "%-24s no required text\n", rbx
    .else
        print "%-24s '%S' exact %d\n", rbx, rax, rdx, rcx
    .endif
    regex_free r13
    inc r12
    jmp .next
.done:
    sys_exit 0
```
```text
error                    'error' exact 1
^\s*#\s*define\s+(\w+)   'define' exact 0
colou?r                  'colo' exact 0
(cat|dog)s?              no required text
x{3}y+                   'xxxy' exact 0
```

## Notes
- With `REGEX_ICASE` the text is in lowercase and matches in either case: search with [[mem_find_nocase]].
- It is the longest run of plain bytes outside alternatives and optional parts; `x{3}y+` gives `xxxy` (three `x` and at least one `y`). Classes, `.` and alternatives end a run; `^`, `$`, `\b` do not (they take no bytes). A `\n` ends a run too, so the text never spans two lines.
- [[regex_search]], [[regex_exec]] and [[regex_find_line]] already use it: no copy of it in the text means no match, found in SIMD time. A program needs it only for its own tricks (search many files for the text first, or show it to the user).

## Under the hood
[[nk_regex_literal]] returns what [[regex_compile]] worked out from the pattern's tree.

## See also
- [[regex_find_line]], [[mem_find]]
- [[regex.inc]]
