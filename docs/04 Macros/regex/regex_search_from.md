---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_search_from

Find the first match that starts at offset `FROM` or later: the way to walk through all matches of a text.

## Syntax
```nasm
regex_search_from H, BUF, LEN, FROM
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | a handle from [[regex_compile]] | label, register, `qword [mem]` |
| `BUF` | the text | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |
| `FROM` | the offset where the search starts (0 to `LEN`) | register, immediate, `qword [mem]` |

## Result
- As [[regex_search]]: `rax` = 1, `rdx` = start, `rcx` = end (offsets from `BUF`, not from `FROM`), or `rax` = 0. `FROM` > `LEN` gives 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7 (`ymm0`–`ymm7` on AVX2: the searches [[mem_find]] and [[mem_chr]]), flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_search_from.asm - every match in a text, also empty ones
%include "regex.inc"
%include "fmt.inc"

section .bss
text: resq 1                            ; the text being searched

section .data
text1: db "cat catalog concat cat", 0
text2: db "aab", 0

section .text
global _start
_start:
    mov qword [text], text1
    regex_compile "\bcat\w*", 0
    mov rbx, rax
    call all_matches
    regex_free rbx
    mov qword [text], text2
    regex_compile "a*", 0               ; can match the empty string
    mov rbx, rax
    call all_matches
    regex_free rbx
    sys_exit 0

; all_matches: print every match of regex rbx in [text]
all_matches:
    mov rbp, [text]
    strlen rbp
    mov r12, rax                        ; length
    xor r13d, r13d                      ; where to go on
.next:
    regex_search_from rbx, rbp, r12, r13
    test rax, rax
    jz .done
    mov r14, rdx
    mov r15, rcx
    lea rsi, [rbp + r14]
    mov rcx, r15
    sub rcx, r14
    print "[%d,%d) '%S'  ", r14, r15, rsi, rcx
    mov r13, r15                        ; on after the match ...
    .if r15 == r14                      ; ... or one further if it was empty
        inc r13
    .endif
    cmp r13, r12
    jbe .next
.done:
    print "\n"
    ret
```
```text
[0,3) 'cat'  [4,11) 'catalog'  [19,22) 'cat'  
[0,2) 'aa'  [2,2) ''  [3,3) ''
```

## Notes
- The bytes before `FROM` still count as context: `^` matches at `FROM` only if it is offset 0 (or follows a `\n` with `REGEX_MULTILINE`), and `\b` looks at the byte before `FROM`. This is what Python's `pattern.search(text, pos)` does.
- **Empty matches:** after a match that ended where it started, search on from `end + 1`, as the example does; otherwise you get the same empty match again forever. After a non-empty match, go on from its end. This gives the same list as Python's `re.finditer`.

## Under the hood
[[nk_regex_search_from]]: the required text is looked for from `FROM` on; then the Pike VM starts its threads at `FROM` (two capture slots: the match's start and end).

## See also
- [[regex_search]], [[regex_exec]]
- [[regex.inc]]
