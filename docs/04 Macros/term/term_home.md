---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_home

Move the cursor to the top-left corner of the screen (row 1, column 1) without clearing anything.

**Emits:** `ESC [H` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_home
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
    term_home                   ; cursor to row 1, column 1
    print_lit "Overwrites the first line"
    term_clear_eol              ; and wipes the rest of that line
    print_nl
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
^[[HOverwrites the first line^[[K
```

## Notes
- Same as `term_goto 1, 1`, but a constant string, so no `libnasmkit` call.
- Redrawing from the home position over the old frame, with [[term_clear_eol]] after each line, flickers less than [[term_clear]] on every frame.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_home  expands to:
    print_lit ESC, "[H"
```

## See also
- [[term_goto]]: any position
- [[term_clear]]
- [[term_clear_eol]]
- [[term_ansi.inc]]
