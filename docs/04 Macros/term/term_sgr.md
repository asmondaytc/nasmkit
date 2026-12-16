---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_sgr

Send any one SGR ("Select Graphic Rendition") code, computed at run time: colors, bold, underline, reset. Use it when the code is in a register; for fixed codes the literal macros are cheaper.

**Emits:** `ESC [Nm`, with `N` in decimal, for example `term_sgr 31` emits `ESC [31m`.

## Syntax
```nasm
term_sgr N
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `N` | the SGR code | **any operand**: register, immediate, `equ` constant, `qword [mem]` |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

Common codes:

| Code | Effect | Literal macro |
|---|---|---|
| 0 | reset everything | [[term_reset]] |
| 1 / 2 / 22 | bold / dim / neither | [[term_bold]], [[term_dim]] |
| 4 / 24 | underline on / off | [[term_underline]] |
| 7 / 27 | reverse on / off | [[term_reverse]] |
| 30–37, 39 | foreground color, default | [[term_fg]] |
| 40–47, 49 | background color, default | [[term_bg]] |
| 90–97 | bright foreground | [[term_fg_bright]] |
| 100–107 | bright background | [[term_bg_bright]] |

## Result
- The sequence goes to stdout with one `write` system call.
- `rax` = the `write` result.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
A rainbow from a loop counter:
```nasm
%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start
_start:
    xor ebx, ebx
.next:
    lea rax, [rbx + 31]         ; 31..36: red .. cyan
    term_sgr rax                ; computed at run time
    print_lit "#"
    inc ebx
    cmp ebx, 6
    jb .next
    term_sgr 0                  ; same as term_reset
    print_nl
    sys_exit 0
```
Piped through `cat -v`:
```text
^[[31m#^[[32m#^[[33m#^[[34m#^[[35m#^[[36m#^[[0m
```

## Notes
- One number per call. Multi-number codes such as 256-color `ESC [38;5;208m` need [[print_lit]] for the fixed part, or several pieces: `print_lit ESC, "[38;5;"`, then [[print_udec]], then `print_lit "m"`.
- The number is printed unsigned in decimal; the terminal ignores codes it does not know.
- Unlike the literal macros, this calls a `libnasmkit` routine and has the full `nk_*` clobber list.

## Under the hood
```nasm
    push N
    pop rdi
    call nk_term_sgr      ; "ESC[" N "m", one write
```
See [[nk_term_sgr]].

## See also
- [[term_fg]], [[term_bg]]: constant colors
- [[term_reset]]
- [[Terminal Colors]]
- [[term_ansi.inc]]
