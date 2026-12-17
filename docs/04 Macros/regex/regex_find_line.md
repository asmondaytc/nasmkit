---
tags: [macro, layer/regex]
layer: "[[regex.inc]]"
---
# regex_find_line

Find the first line of a buffer that the pattern matches, as `grep` does: the fastest way to search big texts.

## Syntax
```nasm
regex_find_line H, BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | a handle from [[regex_compile]] | label, register, `qword [mem]` |
| `BUF` | the text: lines ended by `\n` (the last one may lack it) | label, register, `qword [mem]` |
| `LEN` | its length in bytes | register, immediate, `qword [mem]` |

## Result
- `rax` = 1: `rdx` = offset of the first matching line's first byte, `rcx` = offset of its end (its `\n`, or `LEN` for a last line without one).
- `rax` = 0: no line matches (`-ENOMEM` as in [[regex_search]]).
- To go on: search again from `BUF + rcx + 1`, with `LEN` reduced by the same amount (stop when nothing is left).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7 (`ymm0`–`ymm7` on AVX2: the searches [[mem_find]] and [[mem_chr]]), flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; regex_find_line.asm - a small grep over a text in memory
%include "regex.inc"
%include "fmt.inc"

section .data
text: db "mov rax, 1", 10
      db "; load the counter", 10
      db "add rbx, 0x10", 10
      db "loop: dec rcx", 10
      db "jnz loop", 10
      db "mov rdi, 0xff", 10
text_len equ $ - text

section .text
global _start
_start:
    regex_compile "\b0x[0-9a-f]+\b|^\w+:", REGEX_ICASE
    mov rbx, rax
    mov r12, text                       ; where the rest of the text starts
    mov r13, text_len                   ; and its length
.next:
    regex_find_line rbx, r12, r13
    test rax, rax
    jz .done
    lea rsi, [r12 + rdx]                ; the line
    mov r14, rcx                        ; its end (offset in the rest)
    sub rcx, rdx
    print "%S\n", rsi, rcx
    inc r14                             ; go on after its '\n'
    add r12, r14
    sub r13, r14
    jg .next                            ; (also stops at the very end)
.done:
    regex_free rbx
    sys_exit 0
```
```text
add rbx, 0x10
loop: dec rcx
mov rdi, 0xff
```

## Notes
- **Each line is matched alone**, like `grep`: `^` and `$` are the line's start and end (with or without `REGEX_MULTILINE`), and a pattern that needs a `\n` never matches. After the last `\n` there is no extra empty line.
- Which part of the line matched does not matter here; to show it (to color it, as in [[Recipe - Match Text with Regular Expressions]]), run [[regex_search]] on the line found.
- Uses up to about 90 KiB of stack for the DFA (programs up to 512 instructions; bigger ones use the VM and 32 KiB).
- Several threads can search different buffers with one handle at the same time.

## Under the hood
[[nk_regex_find_line]]: if the pattern has a required text ([[regex_literal]]), [[mem_find]] jumps to its next copy and [[mem_rchr]] / [[mem_chr]] find the line around it; a pattern that is only text needs nothing more. Else the line is tested by a **lazy DFA** built during the call: a state is a set of VM threads, and its row of next states (one per byte class, bytes the pattern cannot tell apart share one) is filled in when first needed, so most bytes cost one table lookup. If its 64 KiB fill up, the DFA starts over empty and the VM does that line; after four times the VM does the rest. Without a required text, each line is found with [[mem_chr]].

## See also
- [[regex_search]], [[regex_literal]]
- [[Recipe - Match Text with Regular Expressions]]
- [[regex.inc]]
