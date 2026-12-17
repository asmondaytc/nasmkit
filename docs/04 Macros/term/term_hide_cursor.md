---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_hide_cursor

Hide the text cursor. Full-screen programs and animations hide it while drawing so it does not flicker around the screen.

**Emits:** `ESC [?25l` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_hide_cursor
```

## Parameters
None.

## Result
- The escape sequence is written to stdout with one `write` system call. The terminal acts on it; nothing visible is printed.
- `rax` = the number of bytes written, or `-errno`.

## Registers
- **Clobbers:** rax, rcx, r11 (the `syscall` instruction), rdi, rsi, rdx
- **Also writes** the byte `nk_term_cursor_hidden` in libnasmkit (to 1), which tells [[term_cleanup]] what to undo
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
- **Show it again before exit** with [[term_show_cursor]] (or [[term_cleanup]]) on the normal exit path. The shell does not restore it. Once [[term_raw]] is active, error exits ([[die]], [[or_die]], [[fail]], [[quit]]) and Ctrl-C show it again automatically, because the macro records that the cursor is hidden. Without `term_raw`, or after a plain [[sys_exit]], a user whose cursor vanished can type `tput cnorm` or `reset`.
- Without [[term_raw]], [[die]], [[or_die]] and [[fail]] exit without showing the cursor: call [[term_cleanup]] (or [[term_show_cursor]]) before them.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_hide_cursor  expands to:
    print_lit ESC, "[?25l"
    mov byte [nk_term_cursor_hidden], 1   ; remembered for term_cleanup
```

## See also
- [[term_show_cursor]]
- [[term_alt_screen]]
- [[Recipe - Interactive Terminal Program]]
- [[term_ansi.inc]]
