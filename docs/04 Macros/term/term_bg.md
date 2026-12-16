---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_bg

Set the background color for everything printed after it.

**Emits:** `ESC [40+COLOR m`, for example `term_bg BLUE` emits `ESC [44m`.

## Syntax
```nasm
term_bg COLOR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `COLOR` | color number 0–7, or 9 for the default | **assembly-time constant only**: `BLACK` `RED` `GREEN` `YELLOW` `BLUE` `MAGENTA` `CYAN` `WHITE`, `DEFAULT` (9), a number, or a constant expression |

| Constant | Value | Code emitted |
|---|---|---|
| `BLACK` | 0 | `ESC [40m` |
| `RED` | 1 | `ESC [41m` |
| `GREEN` | 2 | `ESC [42m` |
| `YELLOW` | 3 | `ESC [43m` |
| `BLUE` | 4 | `ESC [44m` |
| `MAGENTA` | 5 | `ESC [45m` |
| `CYAN` | 6 | `ESC [46m` |
| `WHITE` | 7 | `ESC [47m` |
| `DEFAULT` | 9 | `ESC [49m`: the terminal's default color |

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
    term_bg BLUE
    term_fg WHITE
    print_lit " status bar "
    term_reset
    print_nl
    sys_exit 0
```
Piped through `cat -v`:
```text
^[[44m^[[37m status bar ^[[0m
```

## Notes
- **Constants only.** The code is computed when the program is assembled, and the whole sequence becomes one string in `.rodata`. A register is rejected by NASM:
  ```text
  prog.asm:7: error: non-constant value given to `%assign'
  ```
  For a color chosen at run time, compute the code and use [[term_sgr]]: `lea rax, [rbx + 40]` / `term_sgr rax`.
- `term_bg DEFAULT` (49) returns to the default background.
- [[term_clear]] and [[term_clear_eol]] fill with the current background on most terminals.
- The color stays on until changed or reset with [[term_reset]]. Reset before exit, or the shell prompt keeps the color.
- The terminal's color scheme decides the exact shade of each number.
- 256-color and true-color codes take several numbers (`ESC [38;5;208m`). Write them with [[print_lit]]: `print_lit ESC, "[38;5;208m"`.
- A literal, like [[print_lit]]: a direct [[sys_write]] that clobbers `rdx`.

## Under the hood
```nasm
    ; term_bg BLUE  expands to:
    %assign n 40 + (BLUE)        ; 44
    %defstr s n                       ; "44"
    print_lit ESC, "[", "44", "m"
```

## See also
- [[term_fg]]: foreground
- [[term_bg_bright]]
- [[term_reverse]]: swap colors without choosing them
- [[term_sgr]], [[term_reset]]
- [[term_ansi.inc]]
