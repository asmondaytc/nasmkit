---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_clear_line

Erase the whole line the cursor is on and move the cursor to column 1 of that line. Used for status lines and progress counters that rewrite themselves.

**Emits:** `ESC [2K CR` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_clear_line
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
    print_lit "Working..."
    term_clear_line             ; erase the whole line, cursor to column 1
    print_lit "Done.", 10
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
Working...^[[2K^MDone.
```

## Notes
- The sequence is `ESC [2K` (erase entire line, cursor stays) followed by a carriage return (byte 13), which moves to column 1.
- The cursor stays on the same row: nothing scrolls.
- On a pipe or file the bytes are stored, not acted on: `prog > log` gets the escape codes. Programs that must also write clean logs should check whether stdout is a terminal (for example with [[sys_ioctl]] `TCGETS`).
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal.

## Under the hood
```nasm
    ; term_clear_line  expands to:
    print_lit ESC, "[2K", 13
```

## See also
- [[term_clear_eol]]: erase only to the right
- [[term_clear]]
- [[term_home]]
- [[term_ansi.inc]]
