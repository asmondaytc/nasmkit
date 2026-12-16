---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_starts

Test whether a string begins with a given prefix: `rax` = 1 or 0.

## Syntax
```nasm
str_starts S, PREFIX
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | address of the string to test | label, register, `qword [mem]` |
| `PREFIX` | address of the prefix | label, register, `qword [mem]` |

## Result
- `rax` = 1 if `S` starts with `PREFIX` (an empty prefix always matches), else 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_starts.asm - prefix test on each command-line argument
%include "str.inc"
%include "fmt.inc"

cstr dashes, "--"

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
    str_starts rbx, dashes
    test rax, rax
    jz .plain
    print "option:   %s\n", rbx
    jmp .advance
.plain:
    print "argument: %s\n", rbx
.advance:
    inc r14
    jmp .next
.done:
    sys_exit 0
```
Run as `./build/str_starts --verbose file.txt -n`:
```text
option:   --verbose
argument: file.txt
argument: -n
```

## Notes
- Only the length of `PREFIX` is compared; `S` may be longer.
- Case-sensitive.

## See also
- [[str_ends]], [[str_eq]], [[str_find]]
- [[str.inc]]
