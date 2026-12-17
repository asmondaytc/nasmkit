---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_compile

Compile a regular expression for the searches of [[regex.inc]]: `rax` = a handle, or 0 with an error message and its place in the pattern.

## Syntax
```nasm
regex_compile PATTERN, FLAGS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATTERN` | the pattern, a NUL-terminated string (syntax in [[regex.inc#Syntax]]) | label, register, `qword [mem]`, string literal |
| `FLAGS` | 0, or the sum of `REGEX_ICASE` (ASCII letters in either case) and `REGEX_MULTILINE` (`^` `$` at every line) | immediate, register, `qword [mem]` |

## Result
- `rax` = the handle (keep it; pass it to the searches; [[regex_free]] it at the end).
- `rax` = 0 if the pattern is bad (or memory ran out): `rdx` = a message (`"missing )"`, a NUL-terminated string in the library), `rcx` = the byte offset in `PATTERN` where the problem is.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags (no `xmm` register)
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_compile.asm - compile some patterns, report the bad ones
%include "regex.inc"
%include "fmt.inc"

section .data
patterns: dq p1, p2, p3, p4, p5, 0
p1: db "[0-9]{4}-[0-9]{2}-[0-9]{2}", 0
p2: db "(error|warning): (.*", 0
p3: db "colou?r", 0
p4: db "a{2000}", 0
p5: db "[z-a]", 0

section .text
global _start
_start:
    xor r12d, r12d
.next:
    mov rbx, [patterns + r12 * 8]
    test rbx, rbx
    jz .done
    regex_compile rbx, 0
    .if rax == 0
        print "%-28s regex: %s at %d\n", rbx, rdx, rcx
    .else
        mov r13, rax
        regex_groups r13
        print "%-28s ok, %d groups\n", rbx, rax
        regex_free r13
    .endif
    inc r12
    jmp .next
.done:
    sys_exit 0
```
```text
[0-9]{4}-[0-9]{2}-[0-9]{2}   ok, 0 groups
(error|warning): (.*         regex: missing ) at 17
colou?r                      ok, 0 groups
a{2000}                      regex: repeat count too big (max 1000) at 1
[z-a]                        regex: bad range in [ ] at 1
```

## Notes
- The messages: `missing )` (at its `(`), `unmatched )`, `missing ]` (at its `[`), `nothing to repeat` (`*a`, `^*`, `\b+`), `multiple repeat` (`a**`, `a*+`), `repeat count too big (max 1000)`, `repeat min is greater than max`, `bad range in [ ]` (`[z-a]`, `[\d-z]`), `bad escape` (`\q`, an unknown letter), `bad \x escape (needs two hex digits)`, `pattern ends with \`, `backreferences are not supported`, `unknown (? group (only (?: is supported)`, `too deeply nested` (groups nested more than 999 deep), `pattern too big` (more than 65536 instructions, as `(x{1000}){100}`), `out of memory`. The test suite checks each with its offset.
- A pattern given as a string literal (`regex_compile "\d+", 0`) is put in `.rodata` by the macro; write it in **double quotes**: in backquote strings NASM itself turns `\d` and `\b` into other bytes.
- Compiling costs microseconds: compile once, before a loop, not for every line.
- One handle can be used by any number of threads at the same time.

## Under the hood
[[nk_regex_compile]]: a recursive-descent parser builds a tree of the pattern, which is compiled to Pike VM instructions; then the required text ([[regex_literal]]), the bytes a match can start with, and the byte classes for the DFA of [[regex_find_line]] are worked out. Everything goes into one heap block.

## See also
- [[regex_free]], [[regex_search]], [[regex_groups]]
- [[regex.inc]]
