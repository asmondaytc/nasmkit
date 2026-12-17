---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_dim

Switch on dim (faint) text for everything printed after it, until [[term_reset]]. Good for hints and less important text.

**Emits:** `ESC [2m` (`ESC` is byte 27, `\x1b`)

## Syntax
```nasm
term_dim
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
    term_dim
    print_lit "(dim hint)"
    term_reset
    print_nl
    sys_exit 0
```
Piped through `cat -v`, which shows `ESC` as `^[` and a carriage return as `^M`:
```text
^[[2m(dim hint)^[[0m
```

## Notes
- SGR code 2. Not every terminal supports it; unsupported, it shows as normal text.
- SGR 22 (`term_sgr 22`) ends both bold and dim.
- This is a literal: a constant string in `.rodata` and a direct [[sys_write]], like [[print_lit]]. It works in `_start` and `main` programs and needs no library code. Like every `print_lit`, it clobbers `rdx`.
- Output to a pipe or file contains the raw escape bytes. The macros do not check whether stdout is a terminal: [[is_tty]] `STDOUT` tells.

## Under the hood
```nasm
    ; term_dim  expands to:
    print_lit ESC, "[2m"
```

## See also
- [[term_bold]]
- [[term_reset]]
- [[term_sgr]]
- [[term_ansi.inc]]
