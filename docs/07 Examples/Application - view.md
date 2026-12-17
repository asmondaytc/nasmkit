---
tags: [example, application]
---
# Application - view

A file viewer for the terminal, like a small `less`, in about 500 lines over three source files. It is the [[ncurses.inc]] model program: [[curses_start]], [[mvprint]], [[curses_color]], [[curses_key]] and [[curses_size]], text cut to the window with [[curses_addspan]], [[curses_addn_dots]] and [[curses_fill]], a file split into lines in place, search with highlighted matches, and a window that can be resized.

```text
line 57 has the needle in it, needle twice
line 58
line 59
...
line 79
 t.txt  lines 57-79 of 100  79%
```
(Both `needle`s are shown black on yellow; the status line is black on green.)

## Using it
```text
view [-n] FILE        -n: start with line numbers
```
| Key | Action |
|---|---|
| Down, `j`, Enter / Up, `k` | one line on / back |
| Space, PgDn, `f` / PgUp, `b` | a page on / back |
| Home, `g` / End, `G` | first / last line |
| Left / Right | scroll sideways by 8 columns |
| `/` | search: type the text, Enter (Esc cancels); the view jumps to the first line at or after the top that contains it |
| `n` / `N` | next / previous match |
| `l` | line numbers on / off |
| `q` | quit |

A file that cannot be read is reported the usual way (`view: /nonexistent: No such file or directory`, exit status 1); no file gives the usage line and exit status 2.

## Building and running
```sh
nkbuild apps/view
apps/view/build/view README.md
```
`make install` (and the Debian package) installs it as the command `nkview`: Debian's vim already has a `view`.
`make test` drives it in a private tmux session (pages, search, highlighting, the end of the file, line numbers, a window resize, an empty file and a Windows (CRLF) file) and checks the screen each time. See [[Running the Tests]].

## How it is organised
```text
apps/view/
  nkproject            name = view, sources = src/*.asm, include = include
  include/view.inc     the shared header: the layers, struc Line, color pairs, externs
  src/text.asm         text_load (file -> lines), text_find (search)
  src/screen.asm       drawing: lines with tabs expanded, matches marked, status line, the search prompt
  src/main.asm         arguments, the key loop, scrolling
```
`view.inc` includes `ncurses.inc`; the `.asm` files include only `view.inc`. nkbuild still links ncurses, because it reads the list of everything each file included from NASM's dependency files ([[Building with nkbuild#Linking rules]]).

## The text: text.asm
[[read_file]] gives the whole file in one writable buffer. `text_load` walks it once: each newline becomes a NUL, so every line is a C string in place (no copying), and a `Line` struct (`ptr`, `len`) goes into a [[vec.inc|vec]] with [[vec_add]]. A CR before the newline (Windows files) is dropped the same way. `text_find` runs [[str_find]] on line after line, forwards or backwards.

## The screen: screen.asm
Each visible line is first **expanded** into a buffer: a tab becomes spaces up to the next multiple of 8, other control characters become `?`. Display columns are counted per character with [[utf8_decode]] and [[char_width]]: a Chinese character or an emoji takes two columns, a combining accent none, so tab stops and sideways scrolling stay right. A wide character cut by the left or right edge is shown as spaces; invalid UTF-8 bytes are shown as `?`. Then every occurrence of the search text in the expanded line is **marked**, byte by byte, with [[mem_eq]]; every character then takes the mark of its first byte, and a combining accent that of the character before it, so the color never changes inside a character. Drawing cuts the line into **pieces** of one mark each and draws each with [[curses_addspan]], in the match color (`attron`/`attroff`) or not. `curses_addspan` leaves out the columns left of the sideways scroll, stops at the right edge, and shows a wide character cut by either edge as spaces; it returns the columns it drew and what is left of the scroll, which the next piece starts from:

```nasm
        curses_addspan rax, rcx, r13, r14   ; piece, its bytes, skip, columns left
        sub r14, rax                        ; columns left for the next piece
        mov r13, rdx                        ; columns still to leave out
```

The status line is built with [[sprint]], drawn with [[curses_addn_dots]] (a long file name ends in `…` on a narrow window) and padded to the full width with [[curses_fill]], in `COLOR_PAIR(PAIR_STATUS) | A_BOLD`. The search prompt uses the same bottom line: it reads keys with [[curses_key]] and redraws what was typed until Enter or Esc.

## The loop: main.asm
Every key leads to a new top line, which `scroll_to` keeps between 0 and *lines − screen rows*; then the whole screen is redrawn (ncurses sends only what changed). A window resize arrives as `KEY_RESIZE`; the redraw reads the new size with [[curses_size]], so nothing else is needed.

## Things worth copying
- **Give the terminal back on every exit.** [[curses_start]] arranges it for [[die]], [[fail]] and crashes; the normal path calls [[curses_end]].
- **C `bool` results are in `al` only** (`has_colors`, `isendwin`): see [[ccall]].
- **Keep state in `.bss` variables** shared through the header (`top`, `left`, `pattern`), and keep values that must survive a macro call in rbx and r12–r15.

## See also
- [[ncurses.inc]], [[Application - todo]] (a full-screen program without ncurses, with [[term_ansi.inc]])
- [[Multi-file Projects]]
