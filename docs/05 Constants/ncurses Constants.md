---
tags: [constants]
source: include/ncurses.inc
---
# ncurses Constants

Colors, attributes and key codes defined in [[ncurses.inc]].

## Colors
For [[curses_color]] `N, FG, BG` (which calls `init_pair`).

| Name | Value |
|---|---|
| `COLOR_BLACK` | 0 |
| `COLOR_RED` | 1 |
| `COLOR_GREEN` | 2 |
| `COLOR_YELLOW` | 3 |
| `COLOR_BLUE` | 4 |
| `COLOR_MAGENTA` | 5 |
| `COLOR_CYAN` | 6 |
| `COLOR_WHITE` | 7 |
| `COLOR_DEFAULT` | -1 |

`COLOR_DEFAULT` (-1) means "the terminal's own color"; it works after `use_default_colors`, which [[curses_start]] calls when the terminal has colors.

## Attributes
For `attron`, `attroff`, `attrset`, and ORed into a character for `addch`. Combine with `|`.

| Name | Value | Effect |
|---|---|---|
| `A_NORMAL` | 0 | no attributes |
| `A_STANDOUT` | 1 << 16 (0x10000) | the terminal's "best highlight" (usually reverse) |
| `A_UNDERLINE` | 1 << 17 (0x20000) | underline |
| `A_REVERSE` | 1 << 18 (0x40000) | reverse video |
| `A_BLINK` | 1 << 19 (0x80000) | blink |
| `A_DIM` | 1 << 20 (0x100000) | dim |
| `A_BOLD` | 1 << 21 (0x200000) | bold |
| `COLOR_PAIR(n)` | n << 8 | use color pair `n` (defined with `init_pair`) |

```nasm
    ccall init_pair, 1, COLOR_YELLOW, COLOR_BLUE
    ccall attron, COLOR_PAIR(1) | A_BOLD
    ccall mvaddstr, 0, 0, title
    ccall attroff, COLOR_PAIR(1) | A_BOLD
    ccall mvaddch, 5, 10, '@' | A_REVERSE
```

## Return value
| Name | Value | Meaning |
|---|---|---|
| `ERR` | -1 | failure, or "no key" from `getch` in `nodelay`/`timeout` mode |

Compare with `eax`: `cmp eax, ERR`. (`OK` = 0 is not defined; test with `test eax, eax`.)

## Key codes
What `getch` (and [[curses_key]]) returns for special keys **after `keypad`**: [[curses_start]] turns it on, or `ccall keypad, qword [stdscr], TRUE` by hand. Without `keypad`, these keys arrive as escape sequences. Values are written in octal, as in `curses.h` (NASM: `0402o`).

| Name | Value (octal) | Decimal | Key |
|---|---|---|---|
| `KEY_DOWN` | 0402 | 258 | down arrow |
| `KEY_UP` | 0403 | 259 | up arrow |
| `KEY_LEFT` | 0404 | 260 | left arrow |
| `KEY_RIGHT` | 0405 | 261 | right arrow |
| `KEY_HOME` | 0406 | 262 | Home |
| `KEY_BACKSPACE` | 0407 | 263 | Backspace (some terminals send 127 instead) |
| `KEY_F(n)` | 0410 + n | 264 + n | function key Fn: `KEY_F(1)` = 265 |
| `KEY_DC` | 0512 | 330 | Delete |
| `KEY_NPAGE` | 0522 | 338 | Page Down |
| `KEY_PPAGE` | 0523 | 339 | Page Up |
| `KEY_ENTER` | 0527 | 343 | keypad Enter (the main Enter key gives 10) |
| `KEY_END` | 0550 | 360 | End |
| `KEY_RESIZE` | 0632 | 410 | the terminal was resized; `LINES`/`COLS` are updated |

Ordinary keys come back as their character code: `'q'` = 113, Esc = 27, Tab = 9, Enter = 10.

```nasm
.key:
    ccall getch
    cmp eax, KEY_UP
    je .up
    cmp eax, KEY_F(10)
    je .quit
    cmp eax, 'q'
    je .quit
```

## See also
- [[ncurses.inc]]
- [[Example - curses_demo]]
- [[Terminal Colors]]: the ANSI equivalents without a library
- `man curs_getch`, `man curs_attr`, `man curs_color`
