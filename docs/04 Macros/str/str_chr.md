---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_chr

Find the first occurrence of a byte in a NUL-terminated string: `rax` = its address, or 0.

## Syntax
```nasm
str_chr S, CHAR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | address of the string | label, register, `qword [mem]` |
| `CHAR` | the byte to look for (low 8 bits are used) | immediate such as `'='`, register |

## Result
- `rax` = address of the first matching byte, or 0 if there is none.
- With `CHAR` = 0 it returns the address of the terminating zero (the end of the string).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_chr.asm - split "name=value" at the first '='
%include "str.inc"
%include "fmt.inc"

cstr setting, "color=dark blue"

section .text
global _start
_start:
    str_chr setting, '='
    test rax, rax
    jz .no_eq
    lea rbx, [setting]
    mov rcx, rax
    sub rcx, rbx                ; length of the name
    inc rax                     ; value starts after '='
    print "name [%S] value [%s]\n", rbx, rcx, rax
    sys_exit 0
.no_eq:
    print "no '=' in the setting\n"
    sys_exit 1
```
```text
name [color] value [dark blue]
```

## Notes
- The address it returns is inside `S`. Subtract the start to get an index or the length before it, as above, and print pieces with `%S` ([[print]]).
- To split the string in place, write a zero at the found address. That needs a writable copy: a [[cstr]] string is read-only.
- Searches for one byte, so a UTF-8 character of several bytes needs [[str_find]].

## Under the hood
[[nk_str_chr]] loops a byte at a time.

## See also
- [[str_find]], [[next_token]]
- [[str.inc]]
