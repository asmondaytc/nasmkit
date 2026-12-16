---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_fg

Set the foreground (text) color for everything printed after it.

**Emits:** `ESC [30+COLOR m`, for example `term_fg GREEN` emits `ESC [32m`.

## Syntax
```nasm
term_fg COLOR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `COLOR` | color number 0–7, or 9 for the default | **assembly-time constant only**: `BLACK` `RED` `GREEN` `YELLOW` `BLUE` `MAGENTA` `CYAN` `WHITE`, `DEFAULT` (9), a number, or a constant expression |

| Constant | Value | Code emitted |
|---|---|---|
| `BLACK` | 0 | `ESC [30m` |
| `RED` | 1 | `ESC [31m` |
| `GREEN` | 2 | `ESC [32m` |
| `YELLOW` | 3 | `ESC [33m` |
| `BLUE` | 4 | `ESC [34m` |
| `MAGENTA` | 5 | `ESC [35m` |
| `CYAN` | 6 | `ESC [36m` |
| `WHITE` | 7 | `ESC [37m` |
| `DEFAULT` | 9 | `ESC [39m`: the terminal's default color |

See [[Terminal Colors]].

## Result
- The escape sequence is written to stdout with one `write` system call.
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
    term_fg GREEN
    print_lit "ok"
    term_fg DEFAULT             ; 39: default foreground, other attributes kept
    print_lit " / "
    term_fg RED
    print_lit "failed"
    term_reset
    print_nl
    sys_exit 0
```
Piped through `cat -v`:
```text
^[[32mok^[[39m / ^[[31mfailed^[[0m
```

## Notes
- **Constants only.** The code is computed when the program is assembled, and the whole sequence becomes one string in `.rodata`. A register is rejected by NASM:
  ```text
  prog.asm:7: error: non-constant value given to `%assign'
  ```
  For a color chosen at run time, compute the code and use [[term_sgr]]: `lea rax, [rbx + 30]` / `term_sgr rax`.
- `term_fg DEFAULT` (39) returns to the default text color and keeps bold, underline and the background, unlike [[term_reset]].
- The color stays on until changed or reset with [[term_reset]]. Reset before exit, or the shell prompt keeps the color.
- The terminal's color scheme decides the exact shade of each number.
- 256-color and true-color codes take several numbers (`ESC [38;5;208m`). Write them with [[print_lit]]: `print_lit ESC, "[38;5;208m"`.
- A literal, like [[print_lit]]: a direct [[sys_write]] that clobbers `rdx`.

## Under the hood
```nasm
    ; term_fg GREEN  expands to:
    %assign n 30 + (GREEN)        ; 32
    %defstr s n                       ; "32"
    print_lit ESC, "[", "32", "m"
```

## See also
- [[term_bg]]: background
- [[term_fg_bright]]: bright colors
- [[term_sgr]]: any code at run time
- [[term_reset]], [[term_bold]]
- [[term_ansi.inc]]
