---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_show_cursor

Make the text cursor visible again after [[term_hide_cursor]].

**Emits:** `ESC [?25h` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_show_cursor
```

## Parameters
None.

## Result
- The escape sequence is written to stdout with one `write` system call. The terminal acts on it; nothing visible is printed.
- `rax` = the number of bytes written, or `-errno`.

## Registers
- **Clobbers:** rax, rcx, r11 (the `syscall` instruction), rdi, rsi, rdx
- **Also writes** the byte `nk_term_cursor_hidden` in libnasmkit (to 0), which tells [[term_cleanup]] what to undo
- **Preserves:** everything else: rbx, rbp, r8–r10, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start
_start:
    term_hide_cursor
    print_lit "Cursor hidden while drawing", 10
    term_show_cursor            ; always show it again before exit
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
^[[?25lCursor hidden while drawing
^[[?25h
```

## Notes
- Harmless if the cursor is already visible, so cleanup code can always send it.
- Put it in the same cleanup path as [[term_restore]], [[term_reset]] and [[term_main_screen]], or use [[term_cleanup]], which does all of them and only shows the cursor if it was hidden.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_show_cursor  expands to:
    print_lit ESC, "[?25h"
    mov byte [nk_term_cursor_hidden], 0   ; remembered for term_cleanup
```

## See also
- [[term_hide_cursor]]
- [[term_restore]]
- [[Recipe - Interactive Terminal Program]]
- [[term_ansi.inc]]
