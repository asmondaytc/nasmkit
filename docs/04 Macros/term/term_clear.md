---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_clear

Clear the whole screen and move the cursor to the top-left corner (row 1, column 1).

**Emits:** `ESC [2J ESC [H` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_clear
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
    term_clear                  ; blank screen, cursor at top left
    print_lit "Top of a clean screen", 10
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
^[[2J^[[HTop of a clean screen
```

## Notes
- `ESC [2J` erases the visible screen; `ESC [H` homes the cursor. Without the second part the cursor would stay where it was.
- Terminals keep the old text in the scrollback; `term_clear` does not erase scrollback. For a full-screen program use [[term_alt_screen]], which leaves the shell's screen untouched.
- Current colors are used for the cleared area on most terminals. Call [[term_reset]] first for a plain background.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_clear  expands to:
    print_lit ESC, "[2J", ESC, "[H"
```

## See also
- [[term_home]]
- [[term_clear_line]], [[term_clear_eol]]
- [[term_alt_screen]]
- [[term_goto]]
- [[term_ansi.inc]]
