---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_ends

Test whether a string ends with a given suffix: `rax` = 1 or 0.

## Syntax
```nasm
str_ends S, SUFFIX
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | address of the string to test | label, register, `qword [mem]` |
| `SUFFIX` | address of the suffix | label, register, `qword [mem]` |

## Result
- `rax` = 1 if the last bytes of `S` equal `SUFFIX` (an empty suffix always matches), else 0. A suffix longer than `S` gives 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_ends.asm - pick files by extension
%include "str.inc"
%include "fmt.inc"

cstr ext, ".asm"

section .text
global _start
_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv
    mov r14, 1
.next:
    cmp r14, r12
    jae .done
    mov rbx, [r13 + r14*8]
    str_ends rbx, ext
    test rax, rax
    jz .skip
    print "assembly source: %s\n", rbx
.skip:
    inc r14
    jmp .next
.done:
    sys_exit 0
```
Run as `./build/str_ends main.asm notes.txt util.asm`:
```text
assembly source: main.asm
assembly source: util.asm
```

## Notes
- It measures both strings first, so each call reads the whole of `S`.
- Case-sensitive: `MAIN.ASM` does not end with `.asm`. Lower-case a copy first if that matters.

## See also
- [[str_starts]], [[str_find]], [[str_lower]]
- [[str.inc]]
