---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_lower

Change the ASCII letters A–Z of a string to lower case, in place. `rax` = the string.

## Syntax
```nasm
str_lower S
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | address of a **writable** NUL-terminated string | label, register, `qword [mem]` |

## Result
- The string is changed in place; `rax` = `S`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_lower.asm - case-insensitive compare: lower both copies first
%include "str.inc"
%include "fmt.inc"

cstr name1, "README.md"
cstr name2, "readme.MD"

section .bss
ca:     resb 32
cb:     resb 32

section .text
global _start
_start:
    str_copy ca, name1, 32
    str_copy cb, name2, 32
    str_lower ca
    str_lower cb
    str_eq ca, cb
    print "%s and %s are the same name ignoring case: %d\n", name1, name2, rax
    sys_exit 0
```
```text
README.md and readme.MD are the same name ignoring case: 1
```

## Notes
- Like [[str_upper]], it needs writable memory: lowering a [[cstr]] string in place crashes with `SIGSEGV`.
- Lower-casing copies of both strings, then [[str_eq]] or [[str_cmp]], is the simple way to compare ignoring case.
- ASCII only.

## Under the hood
[[nk_str_lower]] adds 32 to bytes in `'A'`..`'Z'`.

## See also
- [[str_upper]], [[str_eq]]
- [[str.inc]]
