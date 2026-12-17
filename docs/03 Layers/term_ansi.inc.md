---
tags: [layer]
file: include/term_ansi.inc
---
# term_ansi.inc

Terminal control with ANSI escape sequences, with no library: colors, bold and underline, clearing the screen, moving the cursor, the alternate screen, and raw keyboard input (one key at a time, no echo). Works in `_start` programs and `main` programs alike.

```nasm
%include "term_ansi.inc"
```

## When to use it
- Colored or formatted output in a command-line tool.
- Simple full-screen or interactive programs (menus, games, progress displays) when you do not want the ncurses dependency.
- For windows, panels, automatic screen-size handling and function keys decoded for you, use [[ncurses.inc]] instead.

## What it includes
- [[syscalls.inc]] and [[io.inc]]: all `sys_*`, `print_*` and error macros are available after this one include.

## Linking
No external library. `libnasmkit.a` supplies the runtime macros (`term.o`, which also pulls in `io.o`). See [[Building with nkbuild#Linking rules]].

## Macros

### Constant output
Each expands to one [[print_lit]], a single `write` syscall: they clobber **rax, rcx, rdx, rsi, rdi, r11**.

| Macro | What it does | Sequence |
|---|---|---|
| [[term_clear]] | clear the screen and move the cursor home | `ESC[2J ESC[H` |
| [[term_home]] | cursor to row 1, column 1 | `ESC[H` |
| [[term_clear_line]] | clear the whole current line, cursor to column 1 | `ESC[2K` CR |
| [[term_clear_eol]] | clear from the cursor to the end of the line | `ESC[K` |
| [[term_hide_cursor]] | hide the cursor | `ESC[?25l` |
| [[term_show_cursor]] | show the cursor | `ESC[?25h` |
| [[term_reset]] | reset all colors and attributes | `ESC[0m` |
| [[term_bold]] | bold | `ESC[1m` |
| [[term_dim]] | dim | `ESC[2m` |
| [[term_underline]] | underline | `ESC[4m` |
| [[term_reverse]] | swap foreground and background | `ESC[7m` |
| [[term_alt_screen]] | switch to the alternate screen | `ESC[?1049h` |
| [[term_main_screen]] | back to the normal screen | `ESC[?1049l` |
| [[term_fg]] | foreground color, `COLOR` constant 0–7 or `DEFAULT` | `ESC[30+Cm` |
| [[term_bg]] | background color | `ESC[40+Cm` |
| [[term_fg_bright]] | bright foreground color 0–7 | `ESC[90+Cm` |
| [[term_bg_bright]] | bright background color 0–7 | `ESC[100+Cm` |

`term_fg` and friends compute the code when the program is assembled, so `COLOR` must be a constant (`RED`, `3`), not a register. For a color chosen at run time use [[term_sgr]].

### Run-time
These call routines in `libnasmkit.a`: they clobber **rax, rcx, rdx, rsi, rdi, r8–r11**.

| Macro | What it does |
|---|---|
| [[term_goto]] | move the cursor to `ROW, COL` (1-based); any operands |
| [[term_sgr]] | emit `ESC[Nm` for any SGR code `N` in a register, memory or immediate |
| [[term_raw]] | keyboard to raw mode: no echo, no line buffering; `rax` = 0 or -errno |
| [[term_restore]] | restore the mode saved by `term_raw` |
| [[term_cleanup]] | restore everything: mode, colors, cursor, alternate screen |
| [[read_key]] | `rax` = next byte from stdin, or -1 at end of input or on error |
| [[read_keycode]] | `rax` = next key: a byte, a `TK_*` code for arrows/Home/End/PgUp/PgDn/Insert/Delete, 27 for Esc alone, -1 at end |
| [[term_read_line]] `BUF, SIZE` | line input in raw mode (echo, Backspace, Enter; Esc cancels): `rax` = length or -1 |
| [[term_size]] | `rax` = rows, `rdx` = columns (24 × 80 if stdout is not a terminal) |

## Constants
`BLACK RED GREEN YELLOW BLUE MAGENTA CYAN WHITE` (0–7), `DEFAULT` (9) and `ESC` (27). See [[Terminal Colors]], which also lists the SGR codes for [[term_sgr]].

Key codes from [[read_keycode]]: `TK_UP`, `TK_DOWN`, `TK_RIGHT`, `TK_LEFT`, `TK_HOME`, `TK_END`, `TK_INSERT`, `TK_DELETE`, `TK_PGUP`, `TK_PGDN` (0x101–0x10A) and `TK_ESC` (27). See [[Terminal Colors#Key codes]].

## Externs
From `lib/term.asm`: [[nk_term_goto]], [[nk_term_sgr]], [[nk_term_raw]], [[nk_term_restore]], [[nk_term_cleanup]], [[nk_read_key]], [[nk_read_keycode]], [[nk_term_read_line]], [[nk_term_size]], and the flag bytes [[nk_term_cursor_hidden]] and [[nk_term_alt]]. See [[libnasmkit Routines]].

## Minimal program
```nasm
; l_term.asm - term_ansi.inc: colors and attributes
%include "term_ansi.inc"

section .text
global _start
_start:
    term_bold
    term_fg GREEN
    print_lit "OK"
    term_reset
    print_lit "   "
    term_fg_bright RED
    print_lit "error"
    term_reset
    print_lit "   "
    mov rbx, 4                      ; SGR 4 = underline, from a register
    term_sgr rbx
    print_lit "underlined"
    term_reset
    print_nl
    sys_exit 0
```
In a terminal this prints a bold green `OK`, a bright red `error` and an underlined word. Piped through `cat -v`, the escape sequences become visible (`^[` is ESC):
```text
^[[1m^[[32mOK^[[0m   ^[[91merror^[[0m   ^[[4munderlined^[[0m
```

## Notes
- **Restore the terminal on the normal exit path** with [[term_restore]], [[term_show_cursor]] and [[term_main_screen]], or [[term_cleanup]] for all of them. Error exits ([[die]], [[or_die]], [[fail]], [[quit]]) and Ctrl-C / `SIGTERM` / `SIGHUP` / `SIGQUIT` do it automatically once [[term_raw]] has run; see [[term_raw#Automatic clean-up]]. A plain [[sys_exit]] or a crash does not: if the shell is left without echo, type `reset` and Enter.
- Escape sequences are written even when output goes to a file or pipe. To keep files clean, check whether stdout is a terminal first with [[is_tty]] `STDOUT` ([[io.inc]]).
- [[read_key]] returns one byte. Arrow keys and function keys arrive as several bytes: `ESC`, `[`, then a letter (`A` up, `B` down, `C` right, `D` left). [[read_keycode]] decodes them into one `TK_*` code per key.

## See also
- [[Recipe - Interactive Terminal Program]]
- [[Example - ansi_demo]]
- [[Terminal Colors]]
- [[ncurses.inc]]: the library alternative
