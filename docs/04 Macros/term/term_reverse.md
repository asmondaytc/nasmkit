---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_reverse

Swap foreground and background colors until [[term_reset]]. The usual way to highlight a selected menu item or a status bar, and it works on any color scheme.

**Emits:** `ESC [7m` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_reverse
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
    term_reverse
    print_lit " Selected item "
    term_reset
    print_nl
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
^[[7m Selected item ^[[0m
```

## Notes
- SGR code 7. To end it only, send SGR 27: `term_sgr 27`.
- Spaces are visible in reverse video, so pad a highlighted item with spaces for a solid bar.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_reverse  expands to:
    print_lit ESC, "[7m"
```

## See also
- [[term_bg]]: an explicit background color
- [[term_reset]]
- [[term_sgr]]
- [[term_ansi.inc]]
