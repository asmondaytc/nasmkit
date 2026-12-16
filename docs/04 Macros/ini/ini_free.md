---
tags: [macro, layer/ini]
layer: "[[ini.inc]]"
---
# ini_free

Release a configuration and all its strings.

## Syntax
```nasm
ini_free H
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | the handle from [[ini_load]] or [[ini_parse]] (0 does nothing) | register, `qword [mem]` |

## Result
- Every string from [[ini_get]] and [[ini_at]] for this handle is invalid afterwards.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ini_free.asm - keep what you need, then free
%include "ini.inc"
%include "str.inc"
%include "fmt.inc"

section .rodata
text:   db "[user]", 10, "name = Ada", 10
text_len equ $ - text
section .bss
name:   resb 64

section .text
global _start
_start:
    ini_parse text, text_len
    or_die "parse"
    mov rbx, rax
    ini_get rbx, "user", "name"
    str_copy name, rax, 64          ; copy it: the handle's string goes away
    ini_free rbx
    print "hello, %s\n", name
    sys_exit 0
```
```text
$ ./build/ini_free
hello, Ada
```

## Notes
- Freeing the same handle twice is caught by the heap ([[mem_free]]) and stops the program.

## Under the hood
[[nk_ini_free]] frees each section's key map, the section map, the entry vector, the text copy and the handle.

## See also
- [[ini_load]], [[ini_parse]], [[ini.inc]]
