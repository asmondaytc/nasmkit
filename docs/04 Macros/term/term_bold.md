---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_bold

Switch on bold (bright) text for everything printed after it, until [[term_reset]].

**Emits:** `ESC [1m` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_bold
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
    term_bold
    print_lit "Bold"
    term_reset
    print_lit " normal", 10
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
^[[1mBold^[[0m normal
```

## Notes
- SGR code 1. Some terminals show bold as a brighter color instead of a heavier font.
- Attributes combine: `term_bold` then `term_fg RED` gives bold red text.
- To end bold only, keeping colors, send SGR 22: `term_sgr 22`.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_bold  expands to:
    print_lit ESC, "[1m"
```

## See also
- [[term_dim]], [[term_underline]], [[term_reverse]]
- [[term_reset]]
- [[term_sgr]]
- [[term_ansi.inc]]
