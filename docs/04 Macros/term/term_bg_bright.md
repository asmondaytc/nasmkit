---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_bg_bright

Set a bright background color, codes 100–107.

**Emits:** `ESC [100+COLOR m`, for example `term_bg_bright BLACK` emits `ESC [100m`.

## Syntax
```nasm
term_bg_bright COLOR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `COLOR` | color number 0–7 | **assembly-time constant only**: `BLACK` `RED` `GREEN` `YELLOW` `BLUE` `MAGENTA` `CYAN` `WHITE`, a number, or a constant expression |

| Constant | Value | Code emitted |
|---|---|---|
| `BLACK` | 0 | `ESC [100m` |
| `RED` | 1 | `ESC [101m` |
| `GREEN` | 2 | `ESC [102m` |
| `YELLOW` | 3 | `ESC [103m` |
| `BLUE` | 4 | `ESC [104m` |
| `MAGENTA` | 5 | `ESC [105m` |
| `CYAN` | 6 | `ESC [106m` |
| `WHITE` | 7 | `ESC [107m` |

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
    term_bg_bright BLACK         ; often a dark grey
    print_lit " grey background "
    term_reset
    print_nl
    sys_exit 0
```
Piped through `cat -v`:
```text
^[[100m grey background ^[[0m
```

## Notes
- **Constants only.** The code is computed when the program is assembled, and the whole sequence becomes one string in `.rodata`. A register is rejected by NASM:
  ```text
  prog.asm:7: error: non-constant value given to `%assign'
  ```
  For a color chosen at run time, compute the code and use [[term_sgr]]: `lea rax, [rbx + 100]` / `term_sgr rax`.
- `DEFAULT` makes no sense here (it gives 109). Use `term_bg DEFAULT` to return to the default background.
- `term_bg_bright BLACK` is a dark grey on most color schemes, a common choice for status bars.
- The color stays on until changed or reset with [[term_reset]]. Reset before exit, or the shell prompt keeps the color.
- The terminal's color scheme decides the exact shade of each number.
- 256-color and true-color codes take several numbers (`ESC [38;5;208m`). Write them with [[print_lit]]: `print_lit ESC, "[38;5;208m"`.
- A literal, like [[print_lit]]: a direct [[sys_write]] that clobbers `rdx`.

## Under the hood
```nasm
    ; term_bg_bright BLACK  expands to:
    %assign n 100 + (BLACK)        ; 100
    %defstr s n                       ; "100"
    print_lit ESC, "[", "100", "m"
```

## See also
- [[term_bg]]: normal background colors
- [[term_fg_bright]]
- [[term_reset]]
- [[term_ansi.inc]]
