---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_reset

Turn off all text attributes and colors: bold, dim, underline, reverse, foreground and background all return to the terminal's defaults.

**Emits:** `ESC [0m` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_reset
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
    term_fg RED
    print_lit "error:"
    term_reset                  ; back to normal attributes and colors
    print_lit " plain text", 10
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
^[[1m^[[31merror:^[[0m plain text
```

## Notes
- SGR code 0. Same output as `term_sgr 0`, but a constant string, so no library call.
- Attributes stay on until changed, even across program exit: if your program exits in red, the shell prompt is red. End colored output with `term_reset`.
- It does not touch the cursor, the screen contents or the terminal mode ([[term_raw]]); those have their own macros.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_reset  expands to:
    print_lit ESC, "[0m"
```

## See also
- [[term_sgr]]
- [[term_bold]], [[term_fg]]
- [[Terminal Colors]]
- [[term_ansi.inc]]
