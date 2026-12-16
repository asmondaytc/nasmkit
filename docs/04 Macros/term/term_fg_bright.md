---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_fg_bright

Set a bright foreground (text) color, codes 90–97. Bright colors are the second set of eight in the terminal's 16-color palette.

**Emits:** `ESC [90+COLOR m`, for example `term_fg_bright YELLOW` emits `ESC [93m`.

## Syntax
```nasm
term_fg_bright COLOR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `COLOR` | color number 0–7 | **assembly-time constant only**: `BLACK` `RED` `GREEN` `YELLOW` `BLUE` `MAGENTA` `CYAN` `WHITE`, a number, or a constant expression |

| Constant | Value | Code emitted |
|---|---|---|
| `BLACK` | 0 | `ESC [90m` |
| `RED` | 1 | `ESC [91m` |
| `GREEN` | 2 | `ESC [92m` |
| `YELLOW` | 3 | `ESC [93m` |
| `BLUE` | 4 | `ESC [94m` |
| `MAGENTA` | 5 | `ESC [95m` |
| `CYAN` | 6 | `ESC [96m` |
| `WHITE` | 7 | `ESC [97m` |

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
    term_fg YELLOW
    print_lit "yellow "
    term_fg_bright YELLOW
    print_lit "bright yellow"
    term_reset
    print_nl
    sys_exit 0
```
Piped through `cat -v`:
```text
^[[33myellow ^[[93mbright yellow^[[0m
```

## Notes
- **Constants only.** The code is computed when the program is assembled, and the whole sequence becomes one string in `.rodata`. A register is rejected by NASM:
  ```text
  prog.asm:7: error: non-constant value given to `%assign'
  ```
  For a color chosen at run time, compute the code and use [[term_sgr]]: `lea rax, [rbx + 90]` / `term_sgr rax`.
- `DEFAULT` makes no sense here (it gives 99, which terminals ignore). Use `term_fg DEFAULT` to return to the default color.
- Codes 90–97 are an aixterm extension supported by all common Linux terminals.
- The color stays on until changed or reset with [[term_reset]]. Reset before exit, or the shell prompt keeps the color.
- The terminal's color scheme decides the exact shade of each number.
- 256-color and true-color codes take several numbers (`ESC [38;5;208m`). Write them with [[print_lit]]: `print_lit ESC, "[38;5;208m"`.
- A literal, like [[print_lit]]: a direct [[sys_write]] that clobbers `rdx`.

## Under the hood
```nasm
    ; term_fg_bright YELLOW  expands to:
    %assign n 90 + (YELLOW)        ; 93
    %defstr s n                       ; "93"
    print_lit ESC, "[", "93", "m"
```

## See also
- [[term_fg]]: normal colors
- [[term_bg_bright]]
- [[term_bold]]: some terminals also brighten bold text
- [[term_reset]]
- [[term_ansi.inc]]
