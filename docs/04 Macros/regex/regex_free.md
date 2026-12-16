---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_free

Give the memory of a compiled regular expression back.

## Syntax
```nasm
regex_free H
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | a handle from [[regex_compile]], or 0 (nothing happens) | label, register, `qword [mem]` |

## Result
- None. The handle must not be used again.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_free.asm - a regex per command-line word, freed after use
%include "regex.inc"
%include "fmt.inc"
%include "args.inc"

cstr text, "The quick brown fox jumps over the lazy dog"

section .text
global _start
_start:
    args_init
    mov r12d, 1
.next:
    arg r12
    test rax, rax
    jz .done
    mov r13, rax
    regex_compile r13, REGEX_ICASE
    test rax, rax
    jz .bad
    mov rbx, rax
    strlen text
    regex_search rbx, text, rax
    .if rax == 1
        lea r14, [text + rdx]           ; the match: start ...
        sub rcx, rdx                    ; ... and length
        print "%s: '%S'\n", r13, r14, rcx
    .else
        print "%s: no match\n", r13
    .endif
    regex_free rbx                      ; done with this one
    inc r12
    jmp .next
.bad:
    print "%s: regex: %s at %d\n", r13, rdx, rcx
    inc r12
    jmp .next
.done:
    sys_exit 0
```
```text
qu\w+: 'quick'
z+: 'z'
(o\w)\1: regex: backreferences are not supported at 5
L[a-z]+: 'lazy'
```

## Notes
- The output above is from `./regex_free 'qu\w+' 'z+' '(o\w)\1' 'L[a-z]+'`.
- Freeing while another thread still searches with the handle is a use after free: join the threads first.
- A program that ends anyway need not free its regexes; long-running ones that compile patterns from user input should.

## Under the hood
[[nk_regex_free]] calls [[mem_free]] on the handle (one block holds everything).

## See also
- [[regex_compile]]
- [[regex.inc]]
