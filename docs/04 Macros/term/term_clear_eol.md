---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_clear_eol

Erase from the cursor to the end of the current line. The cursor does not move.

**Emits:** `ESC [K` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_clear_eol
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
    print_lit "1234567890"
    print_lit 13                ; carriage return: back to column 1
    print_lit "abc"
    term_clear_eol              ; erase from the cursor to end of line
    print_nl
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
1234567890^Mabc^[[K
```

## Notes
- Useful after overwriting a line with shorter text: the leftover characters of the old text disappear. In the example `abc` overwrites `123`, and `ESC [K` removes `4567890`.
- `ESC [K` is `ESC [0K`. There are no macros for `ESC [1K` (start of line to cursor); write it with `print_lit ESC, "[1K"`.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_clear_eol  expands to:
    print_lit ESC, "[K"
```

## See also
- [[term_clear_line]]
- [[term_home]]
- [[term_clear]]
- [[term_ansi.inc]]
