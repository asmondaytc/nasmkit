---
tags: [constants]
source: include/term_ansi.inc
---
# Terminal Colors

Color numbers and the escape character from [[term_ansi.inc]], and the SGR ("Select Graphic Rendition") codes that [[term_sgr]] sends.

## Color constants
Use them with [[term_fg]], [[term_bg]], [[term_fg_bright]] and [[term_bg_bright]].

| Name | Value | `term_fg` code | `term_bg` code | bright fg | bright bg |
|---|---|---|---|---|---|
| `BLACK` | 0 | 30 | 40 | 90 | 100 |
| `RED` | 1 | 31 | 41 | 91 | 101 |
| `GREEN` | 2 | 32 | 42 | 92 | 102 |
| `YELLOW` | 3 | 33 | 43 | 93 | 103 |
| `BLUE` | 4 | 34 | 44 | 94 | 104 |
| `MAGENTA` | 5 | 35 | 45 | 95 | 105 |
| `CYAN` | 6 | 36 | 46 | 96 | 106 |
| `WHITE` | 7 | 37 | 47 | 97 | 107 |
| `DEFAULT` | 9 | 39 | 49 | n/a | n/a |

`DEFAULT` restores the terminal's own foreground or background color: `term_fg DEFAULT`. It is not valid with the bright variants.

## Escape
| Name | Value | Meaning |
|---|---|---|
| `ESC` | 27 | the escape character (0x1B) that starts every sequence |

## Key codes
Returned by [[read_keycode]] for keys that the terminal sends as escape sequences. All are above 255, so they never collide with a byte.

| Name | Value | Key |
|---|---|---|
| `TK_UP` | 0x101 | Up arrow |
| `TK_DOWN` | 0x102 | Down arrow |
| `TK_RIGHT` | 0x103 | Right arrow |
| `TK_LEFT` | 0x104 | Left arrow |
| `TK_HOME` | 0x105 | Home |
| `TK_END` | 0x106 | End |
| `TK_INSERT` | 0x107 | Insert |
| `TK_DELETE` | 0x108 | Delete |
| `TK_PGUP` | 0x109 | Page Up |
| `TK_PGDN` | 0x10A | Page Down |
| `TK_ESC` | 27 | Esc pressed on its own |

Use it to send any sequence that has no macro: `print_lit ESC, "[3m"` (italic).

## SGR codes
[[term_sgr]] sends `ESC[Nm` for any number `N`, chosen at run time. The common codes:

| Code | Effect | Macro with the same effect |
|---|---|---|
| 0 | reset everything | [[term_reset]] |
| 1 | bold | [[term_bold]] |
| 2 | dim | [[term_dim]] |
| 3 | italic | none |
| 4 | underline | [[term_underline]] |
| 5 | blink | none |
| 7 | reverse video | [[term_reverse]] |
| 9 | strike-through | none |
| 22 | normal intensity (bold and dim off) | none |
| 23 | italic off | none |
| 24 | underline off | none |
| 27 | reverse off | none |
| 30–37 | foreground color 0–7 | [[term_fg]] |
| 39 | default foreground | `term_fg DEFAULT` |
| 40–47 | background color 0–7 | [[term_bg]] |
| 49 | default background | `term_bg DEFAULT` |
| 90–97 | bright foreground 0–7 | [[term_fg_bright]] |
| 100–107 | bright background 0–7 | [[term_bg_bright]] |

Colors in a register: add the base yourself.
```nasm
    mov rbx, CYAN
    add rbx, 30                 ; 36 = cyan foreground
    term_sgr rbx
```

256-color and true-color sequences have several numbers (`ESC[38;5;Nm`, `ESC[38;2;R;G;Bm`); write them with [[print_lit]] or build them with [[print_udec]] pieces.

## Not the same as ncurses colors
`ncurses.inc` has its own `COLOR_BLACK` … `COLOR_WHITE` with the same values 0–7, used with `init_pair`. See [[ncurses Constants]]. The two sets may be included together.

## See also
- [[term_ansi.inc]]
- [[Example - ansi_demo]]
- `man 4 console_codes`
