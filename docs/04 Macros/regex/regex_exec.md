---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_exec

Find the first match from offset `FROM` on and get the start and end of every `( )` group in it.

## Syntax
```nasm
regex_exec H, BUF, LEN, FROM, CAPS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | a handle from [[regex_compile]] | label, register, `qword [mem]` |
| `BUF` | the text | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |
| `FROM` | where the search starts (as in [[regex_search_from]]) | register, immediate, `qword [mem]` |
| `CAPS` | room for `2 * (groups + 1)` qwords ([[regex_groups]]) | label, register, `qword [mem]` |

## Result
- `rax` = 1: found. `CAPS` holds start and end offsets (from `BUF`): `[CAPS]`, `[CAPS + 8]` the whole match, `[CAPS + 16]`, `[CAPS + 24]` group 1, then group 2 ... Groups are numbered by their `(` from left to right; `(?: )` groups are not counted. A group that took no part in the match: -1 and -1. `rdx`, `rcx` = the whole match, as in [[regex_search]].
- `rax` = 0: no match; `CAPS` is not changed.
- `rax` = `-ENOMEM` (see [[regex_search]]).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7 (`ymm0`–`ymm7` on AVX2: the searches [[mem_find]] and [[mem_chr]]), flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_exec.asm - pick settings out of "key = value" lines with groups
%include "regex.inc"
%include "fmt.inc"
%include "file.inc"

section .data
conf: db "# settings", 10
      db "width = 80", 10
      db "  name=nasmkit   ", 10
      db "broken line", 10
      db "tab_size =4", 10, 0           ; next_line wants a NUL at the end

section .bss
caps:   resq 2 * 3                      ; whole match + 2 groups
cursor: resq 1

section .text
global _start
_start:
    regex_compile "^\s*(\w+)\s*=\s*(\S*)\s*$", 0
    mov rbx, rax
    mov qword [cursor], conf
.line:
    next_line cursor
    test rax, rax
    jz .done
    mov r12, rax                        ; the line
    mov r13, rdx                        ; its length
    regex_exec rbx, r12, r13, 0, caps
    .if rax == 1
        mov rsi, [caps + 16]            ; group 1: the key
        mov rcx, [caps + 24]
        sub rcx, rsi
        add rsi, r12
        mov rdi, [caps + 32]            ; group 2: the value
        mov r8, [caps + 40]
        sub r8, rdi
        add rdi, r12
        print "key '%S' value '%S'\n", rsi, rcx, rdi, r8
    .else
        print "skipped: %S\n", r12, r13
    .endif
    jmp .line
.done:
    regex_free rbx
    sys_exit 0
```
```text
skipped: # settings
key 'width' value '80'
key 'name' value 'nasmkit'
skipped: broken line
key 'tab_size' value '4'
```

## Notes
- A group inside a loop reports its last iteration: `(\w)+` on `abc` gives `c`.
- The groups are the same as Python's `m.span(i)` (checked by the tests on thousands of random patterns), except in rare patterns with a loop around something that can match empty, listed in [[regex.inc#How a match is chosen]].
- Each group costs the search a little: when you need only the span, [[regex_search]] is faster.

## Under the hood
[[nk_regex_exec]] runs the Pike VM with `2 * (groups + 1)` capture slots per thread; when a thread passes a group's `(` or `)` it records the position, and the slots of the winning thread are copied to `CAPS`.

## See also
- [[regex_groups]], [[regex_search_from]]
- [[regex.inc]]
