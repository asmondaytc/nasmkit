---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_groups

How many `( )` groups a compiled pattern has: the size of the array that [[regex_exec]] fills.

## Syntax
```nasm
regex_groups H
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | a handle from [[regex_compile]] | label, register, `qword [mem]` |

## Result
- `rax` = the number of capturing groups (`(?: )` groups are not counted); [[regex_exec]] needs `2 * (rax + 1)` qwords.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_groups.asm - how many ( ) groups, so the caps array fits
%include "regex.inc"
%include "fmt.inc"
%include "heap.inc"

cstr pattern, "(\d+)-(\d+)(?:-(\d+))?"
cstr text, "range 10-20-5"

section .text
global _start
_start:
    regex_compile pattern, 0
    mov rbx, rax
    regex_groups rbx
    mov r12, rax                        ; groups
    lea rdi, [r12 * 2 + 2]              ; 2 qwords for each, + the match
    shl rdi, 3
    mem_alloc rdi
    mov r13, rax                        ; caps
    print "%s has %d groups\n", pattern, r12
    strlen text
    regex_exec rbx, text, rax, 0, r13
    xor r14d, r14d
.group:
    cmp r14, r12
    ja .done
    mov rax, r14
    shl rax, 4                          ; 16 bytes per group
    print "group %d: %d to %d\n", r14, qword [r13 + rax], qword [r13 + rax + 8]
    inc r14
    jmp .group
.done:
    mem_free r13
    regex_free rbx
    sys_exit 0
```
```text
(\d+)-(\d+)(?:-(\d+))? has 3 groups
group 0: 6 to 13
group 1: 6 to 8
group 2: 9 to 11
group 3: 12 to 13
```

## Notes
- Group 3 above is inside an optional part `(?:-(\d+))?`: in a text without the third number it would be -1, -1.

## Under the hood
[[nk_regex_groups]] reads the count from the handle.

## See also
- [[regex_exec]]
- [[regex.inc]]
