---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_underline

Switch on underlined text until [[term_reset]].

**Emits:** `ESC [4m` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_underline
```

## Parameters
None.

## Result
- The escape sequence is written to stdout with one `write` system call. The terminal acts on it; nothing visible is printed.
- `rax` = the number of bytes written, or `-errno`.

## Registers
- **Clobbers:** rax, rcx, r11 (the `syscall` instruction), rdi, rsi, rdx
- **Preserves:** everything else: rbx, rbp, r8–r10, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start
_start:
    print_lit "See "
    term_underline
    print_lit "this"
    term_reset
    print_lit ".", 10
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
See ^[[4mthis^[[0m.
```

## Notes
- SGR code 4. To end underline only, send SGR 24: `term_sgr 24`.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_underline  expands to:
    print_lit ESC, "[4m"
```

## See also
- [[term_bold]], [[term_reverse]]
- [[term_reset]]
- [[term_sgr]]
- [[term_ansi.inc]]
