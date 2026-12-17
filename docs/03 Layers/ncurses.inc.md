---
tags: [layer]
file: include/ncurses.inc
---
# ncurses.inc

Full-screen terminal programs with the ncurses library: windows, colors, attributes, cursor movement, decoded function and arrow keys, the mouse, and automatic handling of the terminal type and size. The file declares the ncurses functions and variables, defines the color, attribute and key constants, and adds helpers for what every program needs: [[curses_start]] / [[curses_end]] (setup, and the terminal given back even after an error or a crash), [[mvprint]] and [[curses_print]] (formatted text, with nasmkit's formats), [[curses_color]], [[curses_key]] and [[curses_size]], and text cut to a number of columns with wide characters done right ([[curses_addn]] and its variants), padded with [[curses_pad]] and [[curses_fill]]. Everything else is called directly with [[ccall]].

```nasm
%include "ncurses.inc"
global main
```

## When to use it
- Interactive full-screen programs: editors, games, dashboards, menus.
- When you want arrow keys, function keys and resizes reported as single key codes (`KEY_UP`, `KEY_F(1)`, `KEY_RESIZE`).
- For simple colored output or a key-at-a-time loop without a library, [[term_ansi.inc]] is lighter.

## What it includes
- [[ccall.inc]] and [[fmt.inc]] (for [[mvprint]]'s formats), and through them [[syscalls.inc]], [[io.inc]] and [[proc.inc]]: [[print]], [[die]], `.if` and [[proc]] come along.

## Linking
- The program must define **`global main`** (written with [[cfunc]]): ncurses needs libc.
- `nkbuild` sees `%include "ncurses.inc"` and adds `pkg-config --libs ncursesw` (on Debian: `-lncursesw -ltinfo`). Nothing to add by hand. See [[Building with nkbuild#Linking rules]].

## How to call ncurses
- Every function: `ccall name, args…`. Results come back in `eax` (an `int`) or `rax` (a pointer).
- Many functions return `ERR` (-1) on failure, `OK` (0) on success. Compare `eax`, not `rax`: `cmp eax, ERR`.
- `printw` and `mvprintw` are variadic; `ccall` sets `al = 0`, so integer and string arguments work. For a `%f` argument use [[ccallf]].
- Strings must be NUL-terminated: define them with [[cstr]].
- Coordinates are always **row first, then column** (`y, x`), counted from 0.

### Data symbols
The library exports four variables. Their names are addresses of the variables; you almost always want the value.

| Symbol | C type | Use in NASM |
|---|---|---|
| `stdscr` | `WINDOW *` | `ccall keypad, qword [stdscr], TRUE` · `mov rdi, [stdscr]` |
| `curscr` | `WINDOW *` | `qword [curscr]` (rarely needed) |
| `LINES` | `int` | `mov eax, [LINES]` → screen height |
| `COLS` | `int` | `mov eax, [COLS]` → screen width |

Passing `stdscr` without `qword [...]` hands ncurses the address of the variable instead of the window, which crashes. `LINES` and `COLS` are 4-byte `int`s: read them with a 32-bit register (`mov eax, [COLS]`). They are valid after `initscr` and updated on `KEY_RESIZE`.

## Declared functions
Prototypes simplified: `WINDOW *` is a pointer (`rax`, or `qword [stdscr]`), `chtype` is a character code with attribute bits ORed in.

### Start and stop
| Function | C prototype | What it does |
|---|---|---|
| `initscr` | `WINDOW *initscr(void)` | start curses mode; clears the screen |
| `endwin` | `int endwin(void)` | leave curses mode; **always call it before exiting** |
| `isendwin` | `bool isendwin(void)` | `al` = 1 if `endwin` was called and no refresh since |

### Refreshing
| Function | C prototype | What it does |
|---|---|---|
| `refresh` | `int refresh(void)` | show changes to `stdscr` on the terminal |
| `wrefresh` | `int wrefresh(WINDOW *w)` | show changes to a window |
| `doupdate` | `int doupdate(void)` | update the terminal after `wnoutrefresh` calls |

### Clearing
| Function | C prototype | What it does |
|---|---|---|
| `clear` | `int clear(void)` | blank `stdscr` and repaint fully at the next refresh |
| `erase` | `int erase(void)` | blank `stdscr` (no forced repaint; less flicker) |
| `clrtoeol` | `int clrtoeol(void)` | clear from the cursor to the end of the line |
| `clrtobot` | `int clrtobot(void)` | clear from the cursor to the bottom of the screen |
| `wclear` | `int wclear(WINDOW *w)` | `clear` for a window |
| `werase` | `int werase(WINDOW *w)` | `erase` for a window |

### Input modes
| Function | C prototype | What it does |
|---|---|---|
| `cbreak` | `int cbreak(void)` | keys available immediately, Ctrl-C still sends SIGINT |
| `nocbreak` | `int nocbreak(void)` | back to line-buffered input |
| `raw` | `int raw(void)` | like `cbreak`, and Ctrl-C/Ctrl-Z arrive as keys |
| `noraw` | `int noraw(void)` | undo `raw` |
| `echo` | `int echo(void)` | echo typed keys |
| `noecho` | `int noecho(void)` | do not echo typed keys |
| `keypad` | `int keypad(WINDOW *w, bool on)` | decode arrow/function keys into `KEY_*` codes: `ccall keypad, qword [stdscr], TRUE` |
| `nodelay` | `int nodelay(WINDOW *w, bool on)` | `getch` returns `ERR` at once when no key is waiting |
| `halfdelay` | `int halfdelay(int tenths)` | `getch` waits at most `tenths`/10 seconds |
| `timeout` | `void timeout(int ms)` | `getch` on `stdscr` waits at most `ms` ms (-1 = forever, 0 = no wait) |

### Keyboard input
| Function | C prototype | What it does |
|---|---|---|
| `getch` | `int getch(void)` | next key from `stdscr`: `eax` = character, `KEY_*` code or `ERR` |
| `wgetch` | `int wgetch(WINDOW *w)` | next key, refreshing window `w` first |
| `ungetch` | `int ungetch(int ch)` | push a key back for the next `getch` |

### Cursor and output
| Function | C prototype | What it does |
|---|---|---|
| `move` | `int move(int y, int x)` | move the cursor on `stdscr` |
| `wmove` | `int wmove(WINDOW *w, int y, int x)` | move the cursor in a window |
| `addch` | `int addch(chtype ch)` | put one character (with attributes) at the cursor |
| `waddch` | `int waddch(WINDOW *w, chtype ch)` | the same in a window |
| `mvaddch` | `int mvaddch(int y, int x, chtype ch)` | move, then put one character |
| `addstr` | `int addstr(const char *s)` | write a string at the cursor |
| `waddstr` | `int waddstr(WINDOW *w, const char *s)` | the same in a window |
| `mvaddstr` | `int mvaddstr(int y, int x, const char *s)` | move, then write a string |
| `addnstr` | `int addnstr(const char *s, int n)` | write at most `n` bytes (for pointer + length strings) |
| `mvaddnstr` | `int mvaddnstr(int y, int x, const char *s, int n)` | move, then write at most `n` bytes |
| `printw` | `int printw(const char *fmt, ...)` | formatted output, like `printf` |
| `mvprintw` | `int mvprintw(int y, int x, const char *fmt, ...)` | move, then `printw` |
| `wprintw` | `int wprintw(WINDOW *w, const char *fmt, ...)` | `printw` in a window |
| `mvwprintw` | `int mvwprintw(WINDOW *w, int y, int x, const char *fmt, ...)` | move in a window, then `printw` (2 format arguments left in registers) |

### Attributes
| Function | C prototype | What it does |
|---|---|---|
| `attron` | `int attron(int attrs)` | turn attributes on: `ccall attron, COLOR_PAIR(1) \| A_BOLD` |
| `attroff` | `int attroff(int attrs)` | turn attributes off |
| `attrset` | `int attrset(int attrs)` | set exactly these attributes |
| `wattron` | `int wattron(WINDOW *w, int attrs)` | `attron` for a window |
| `wattroff` | `int wattroff(WINDOW *w, int attrs)` | `attroff` for a window |

### Colors
| Function | C prototype | What it does |
|---|---|---|
| `has_colors` | `bool has_colors(void)` | `al` = 1 if the terminal supports colors |
| `start_color` | `int start_color(void)` | enable colors; call after `initscr` |
| `use_default_colors` | `int use_default_colors(void)` | allow -1 as "terminal default" in `init_pair` |
| `init_pair` | `int init_pair(short pair, short fg, short bg)` | define color pair `pair` (1…) as `fg` on `bg` |
| `init_color` | `int init_color(short color, short r, short g, short b)` | redefine a color (0–1000 per channel), if supported |

### Size and position
| Function | C prototype | What it does |
|---|---|---|
| `getmaxy` | `int getmaxy(WINDOW *w)` | number of rows of a window |
| `getmaxx` | `int getmaxx(WINDOW *w)` | number of columns |
| `getcury` | `int getcury(WINDOW *w)` | cursor row |
| `getcurx` | `int getcurx(WINDOW *w)` | cursor column |

(In C, `getmaxyx` is a macro over these two calls.)

### Windows and borders
| Function | C prototype | What it does |
|---|---|---|
| `newwin` | `WINDOW *newwin(int rows, int cols, int y, int x)` | create a window; `rax` = pointer |
| `delwin` | `int delwin(WINDOW *w)` | delete a window |
| `box` | `int box(WINDOW *w, chtype vert, chtype horiz)` | draw a border; `0, 0` = default line characters |
| `wborder` | `int wborder(WINDOW *w, chtype ls, rs, ts, bs, tl, tr, bl, br)` | border with 8 chosen characters: 9 arguments, more than [[ccall]] takes; see [[ccall_raw]] |

### Cursor, timing, bell
| Function | C prototype | What it does |
|---|---|---|
| `curs_set` | `int curs_set(int visibility)` | 0 invisible, 1 normal, 2 very visible |
| `napms` | `int napms(int ms)` | sleep for `ms` milliseconds |
| `beep` | `int beep(void)` | audible bell |
| `flash` | `int flash(void)` | visible bell |

### Mouse
| Function | C prototype | What it does |
|---|---|---|
| `mousemask` | `mmask_t mousemask(mmask_t mask, mmask_t *old)` | choose mouse events to report (`getch` returns `KEY_MOUSE`, 0631 octal) |
| `getmouse` | `int getmouse(MEVENT *ev)` | read the mouse event into a 20-byte `MEVENT`: `short id; int x, y, z; mmask_t bstate` (dwords: x at offset 4, y at 8, bstate at 16) |

`KEY_MOUSE` and the `BUTTON*` mask bits are not defined in `ncurses.inc`; define what you need (`%define KEY_MOUSE 0631o`, `%define ALL_MOUSE_EVENTS 0x0FFFFFFF`).

## Constants
Colors `COLOR_BLACK` … `COLOR_WHITE`, attributes `A_NORMAL` … `A_BOLD`, `COLOR_PAIR(n)`, `ERR` and the key codes `KEY_UP`, `KEY_F(n)`, `KEY_RESIZE` and others: see [[ncurses Constants]].

## The helpers
| Macro | What it does |
|---|---|
| [[curses_start]] | `setlocale`, `initscr`, `cbreak`, `noecho`, `keypad`, colors; `rax` = `stdscr`. [[die]], [[fail]], [[quit]] and [[crash_report]] give the terminal back |
| [[curses_end]] | `endwin` |
| [[mvprint]] ROW, COL, FMT, args | formatted text at a position (`%d %s %x %f`..., 64-bit arguments in any registers) |
| [[curses_color]] N, FG, BG | define color pair N (`COLOR_DEFAULT` = the terminal's own color) |
| [[curses_key]] | `rax` = next key, sign-extended (`ERR` = -1) |
| [[curses_size]] | `rax` = rows, `rdx` = columns |

At the cursor, in the current attributes (color pair, `A_REVERSE` ...):

| Macro | What it does |
|---|---|
| [[curses_print]] FMT, args | formatted text where the cursor is (after other text, or after a change of colors) |
| [[curses_addn]] TEXT, COLS | TEXT cut to COLS columns; `rax` = columns used |
| [[curses_addn_dots]] TEXT, COLS | the same, ending in `…` when cut |
| [[curses_addn_tail]] TEXT, COLS | `…` and the end of TEXT when cut (paths) |
| [[curses_addspan]] PTR, LEN, SKIP, COLS | LEN bytes, the first SKIP columns left out (scrolling sideways), at most COLS drawn; `rdx` = SKIP left, for a line drawn in pieces |
| [[curses_pad]] N | N spaces (fixed-width fields) |
| [[curses_fill]] | spaces to the right edge: selection bars, status lines |

### Text in columns
A terminal cell is not a byte: `日` is 3 bytes and 2 columns, `é` written with a combining accent is 3 bytes and 1 column, and a byte of broken UTF-8 would make the terminal draw something unexpected. `addnstr` cuts by bytes, so a cut can split a character or leave the line too long. The cutting helpers count columns with [[char_width]] (like the C library's `wcwidth`): CJK characters and most emoji take 2, combining accents 0 (drawn with the character before them); control characters (the tab too) and broken bytes show as `?`. A wide character that does not fit is never half-drawn: its column stays a space, so the columns add up exactly and the next field starts where it should.

```nasm
; l_curses3.asm - a selection list: names cut to the window, a bar, a status line
%include "ncurses.inc"

cstr n1, "README.md"
cstr n2, "日本語のとても長いファイル名、もっと長くするために同じ言葉を何度も書いた名前.txt"
cstr n3, "a file name that is much longer than the window is wide, so it ends in dots.txt"

section .data
names: dq n1, n2, n3, 0

section .text
global main
cfunc main
    curses_start
    curses_color 1, COLOR_BLACK, COLOR_GREEN
    curses_size
    mov r13, rdx                        ; columns
    xor ebx, ebx
    .while qword [names + rbx*8] != 0
        .if rbx == 1
            ccall attron, A_REVERSE     ; the selected one: a bar
        .endif
        ccall move, rbx, 0
        curses_print "%2d ", rbx
        lea rax, [r13 - 3]
        curses_addn_dots qword [names + rbx*8], rax
        curses_fill
        ccall attroff, A_REVERSE
        inc rbx
    .endw
    ccall attron, COLOR_PAIR(1)
    ccall move, 4, 0
    curses_addn_tail "/home/ann/projects/2026/december/nasmkit/apps/view/src/and/a/long/way/down/screen.asm", r13
    curses_fill
    ccall attroff, COLOR_PAIR(1)
    ccall refresh
    curses_key
    curses_end
    xor eax, eax
    cret
```
The screen (80×24, captured with tmux; row 1 is a reverse bar to the right edge, row 4 black on green):
```text
 0 README.md
 1 日本語のとても長いファイル名、もっと長くするために同じ言葉を何度も書いた名前…
 2 a file name that is much longer than the window is wide, so it ends in dots.…

…ann/projects/2026/december/nasmkit/apps/view/src/and/a/long/way/down/screen.asm
```

With them a program is short:
```nasm
; l_curses2.asm - the same idea with the helpers
%include "ncurses.inc"

section .text
global main
cfunc main
    curses_start
    curses_color 1, COLOR_YELLOW, COLOR_BLUE
    curses_size
    mov r12, rax
    mov r13, rdx
    ccall attron, COLOR_PAIR(1) | A_BOLD
    mvprint 2, 4, "Hello from ncurses. Press any key."
    ccall attroff, COLOR_PAIR(1) | A_BOLD
    ccall refresh
    curses_key
    mov rbx, rax
    curses_end
    print "screen was %d x %d, you pressed key code %d\n", r13, r12, rbx
    xor eax, eax
    cret
```
```text
screen was 80 x 24, you pressed key code 113
```
[[Application - view]] is a complete program built this way, and lesson 13 of the course ([[Lesson 13 - Full-screen Programs with ncurses]]) teaches it step by step.

## Minimal program (plain ncurses calls)
```nasm
; l_curses.asm - ncurses.inc: show a message, wait for a key
%include "ncurses.inc"

extern printf

cstr hello,  "Hello from ncurses. Press any key."
cstr fmt,    "screen was %d x %d, you pressed key code %d", 10

section .bss
key: resq 1

section .text
global main
cfunc main
    ccall initscr                       ; start curses mode
    ccall noecho
    ccall keypad, qword [stdscr], TRUE  ; stdscr is a pointer variable
    ccall start_color
    ccall init_pair, 1, COLOR_YELLOW, COLOR_BLUE
    ccall attron, COLOR_PAIR(1) | A_BOLD
    ccall mvaddstr, 2, 4, hello         ; row, column, string
    ccall attroff, COLOR_PAIR(1) | A_BOLD
    ccall refresh
    ccall getch                         ; eax = key
    mov [key], rax
    ccall endwin                        ; back to normal terminal mode

    mov eax, [COLS]                     ; COLS and LINES are int variables
    mov ecx, [LINES]
    ccall printf, fmt, rax, rcx, qword [key]
    xor eax, eax
cret
```
The screen shows the message in bold yellow on blue at row 2, column 4. After pressing `q` in an 80×24 terminal, the normal screen comes back and the program prints:
```text
screen was 80 x 24, you pressed key code 113
```

## Notes
- **Always call `endwin`** (or [[curses_end]]), also on error paths. Otherwise the terminal is left without echo and in the alternate screen (type `reset` and Enter to recover). After [[curses_start]], [[die]], [[fail]], [[quit]] and crashes do it for you.
- **C `bool` results are one byte.** `has_colors`, `isendwin`, `can_change_color` and other `bool` functions set only `al`; the rest of `rax` can hold anything. Test `al`, never `eax`.
- **Do not mix in raw writes.** Output through [[sys_write]] or `print_*` macros bypasses ncurses and is overwritten or misplaced at the next refresh. Use `addstr`/`printw`, or print after `endwin`.
- **Nothing appears until `refresh`.** ncurses draws into a memory copy of the screen.
- **`getch` returns an `int`.** Test `eax`: `cmp eax, KEY_UP`, `cmp eax, ERR` (or use [[curses_key]], which sign-extends it into `rax`).
- **`LINES` and `COLS` are `int` variables** (4 bytes): read them with `movsxd rax, dword [LINES]`, or use [[curses_size]].
- **Testing:** `make test` runs ncurses programs in a private tmux session and checks the screen; `tests/tmux_screen.sh KEYS PROGRAM` does the same for your programs ([[Running the Tests]]).
- To debug, run the program in a terminal and attach gdb from another terminal, because the debugger and ncurses fight over one screen. See [[Debugging with edb and gdb]].

## See also
- [[curses_start]], [[mvprint]], [[curses_key]], [[curses_color]], [[curses_size]], [[curses_end]]
- [[curses_print]], [[curses_addn]], [[curses_addn_dots]], [[curses_addn_tail]], [[curses_addspan]], [[curses_pad]], [[curses_fill]]
- [[Application - view]], [[Example - curses_demo]]
- [[Recipe - Interactive Terminal Program]]
- [[ncurses Constants]]
- [[ccall]], [[cfunc]]
- `man ncurses`, `man curs_getch`, `man curs_attr`
