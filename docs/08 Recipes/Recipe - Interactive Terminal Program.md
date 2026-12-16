---
tags: [recipe, layer/term]
---
# Recipe - Interactive Terminal Program

**Goal:** a full-screen terminal program that reacts to single key presses, including the arrow keys, and always leaves the terminal the way it found it. No libraries: [[term_ansi.inc]] only.

## The program

Move an `@` with the arrow keys; `q` or Esc quits and prints the final position.

```nasm
; keys.asm - move a marker with the arrow keys; q or Esc quits
%include "term_ansi.inc"

%define ROWS 10
%define COLS 30

section .data
row:    dq 5                    ; marker position, 1-based
col:    dq 15
pfd:    dd STDIN                ; struct pollfd { int fd; short events, revents; }
        dw POLLIN, 0

section .text
global _start
_start:
    term_raw                    ; keys arrive one at a time, no echo
    jerr .not_a_tty             ; rax = -errno if stdin is not a terminal
    term_alt_screen
    term_hide_cursor

.draw:
    term_clear
    term_bold
    print_lit "arrows move, q or Esc quits"
    term_reset
    term_goto qword [row], qword [col]
    term_fg_bright YELLOW
    print_lit "@"
    term_reset

.key:
    read_key                    ; rax = byte, -1 at end of input
    cmp rax, -1
    je .quit
    cmp rax, 'q'
    je .quit
    cmp rax, ESC
    jne .key                    ; other keys: ignore

    ; ESC alone is the Esc key; ESC [ A..D is an arrow key.
    ; Wait up to 50 ms for the rest of a sequence.
    sys_poll pfd, 1, 50         ; rax = number of ready fds, 0 = timeout
    cmp rax, 0
    jle .quit                   ; nothing followed: Esc was pressed
    read_key
    cmp rax, '['
    jne .key
    read_key
    cmp rax, 'A'
    je .up
    cmp rax, 'B'
    je .down
    cmp rax, 'C'
    je .right
    cmp rax, 'D'
    je .left
    jmp .key

.up:
    cmp qword [row], 2
    jbe .draw
    dec qword [row]
    jmp .draw
.down:
    cmp qword [row], ROWS
    jae .draw
    inc qword [row]
    jmp .draw
.left:
    cmp qword [col], 1
    jbe .draw
    dec qword [col]
    jmp .draw
.right:
    cmp qword [col], COLS
    jae .draw
    inc qword [col]
    jmp .draw

.quit:
    term_restore                ; always undo term_raw before exiting
    term_show_cursor
    term_main_screen
    print_lit "final position: row "
    print_udec qword [row]
    print_lit ", col "
    print_udec qword [col]
    print_nl
    sys_exit 0

.not_a_tty:
    fail "keys: stdin is not a terminal"
```

```sh
tools/nkbuild keys.asm && build/keys
```

The screen shows the bold title line at the top and a yellow `@` at row 5, column 15, moving with the arrows. After quitting:

```text
final position: row 3, col 17
```

That run was recorded with the keys Up, Up, Right, `x` (ignored), Right, Esc, sent through `script` so that the program has a real terminal; the tail of the output (`cat -v` shows ESC as `^[`):

```sh
(sleep 0.3; printf '\033[A'; sleep 0.1; printf '\033[A\033[C'; sleep 0.1; printf 'x\033[C'; \
 sleep 0.1; printf '\033'; sleep 0.5) | script -qfec build/keys /dev/null | cat -v
```
```text
...^[[2J^[[H^[[1marrows move, q or Esc quits^[[0m^[[3;17H^[[93m@^[[0m^[[?25h^[[?1049lfinal position: row 3, col 17^M
```

Without a terminal it refuses to start:

```text
$ build/keys < /dev/null; echo "exit=$?"
keys: stdin is not a terminal
exit=1
```

## Step by step

### 1. Raw mode
[[term_raw]] switches the terminal so that each key is delivered as soon as it is pressed (no waiting for Enter) and is not echoed. It saves the old settings for [[term_restore]]. It returns 0, or `-errno` when stdin is not a terminal (a pipe or a file), which [[jerr]] catches.

### 2. Screen set-up
[[term_alt_screen]] switches to the alternate screen, so the shell's text comes back untouched afterwards. [[term_hide_cursor]] hides the cursor.

### 3. Drawing
Each move redraws everything: [[term_clear]], a title with [[term_bold]] and [[term_reset]], then [[term_goto]] `qword [row], qword [col]` and the marker in [[term_fg_bright]] `YELLOW`. For larger screens, redraw only what changed: move to the old position and print a space, then draw the new one.

### 4. Reading keys
[[read_key]] waits for one byte and returns it in `rax` (0-255), or -1 when input ends. Ordinary keys are one byte: letters, digits, Enter (10: `term_raw` leaves the terminal's CR-to-newline translation on), Tab (9), Backspace (127), Ctrl+letter (1-26).

### 5. Escape sequences
Special keys send several bytes, starting with ESC (27):

| Key | Bytes | In NASM |
|---|---|---|
| Up | ESC `[` `A` | `27, '[', 'A'` |
| Down | ESC `[` `B` | `27, '[', 'B'` |
| Right | ESC `[` `C` | `27, '[', 'C'` |
| Left | ESC `[` `D` | `27, '[', 'D'` |
| Home / End | ESC `[` `H` / ESC `[` `F` | |
| Delete | ESC `[` `3` `~` | |
| F1 | ESC `O` `P` | |

The Esc key alone sends only ESC. To tell the two apart, the program waits briefly for more input with [[sys_poll]]: a key sequence arrives all at once, so if nothing follows within 50 ms, it was the Esc key. `pfd` is a `struct pollfd` (`int fd; short events; short revents;`) asking for `POLLIN` on stdin ([[Time and Poll Constants]]). `sys_poll pfd, 1, 50` returns the number of ready descriptors, 0 on timeout.

Some terminals send ESC `O` `A` instead of ESC `[` `A` when a program has switched them to "application cursor" mode (ncurses does). A robust decoder accepts both `[` and `O` as the second byte.

### 6. Leaving cleanly
Every normal exit goes through `.quit`: [[term_restore]], [[term_show_cursor]], [[term_main_screen]] (or [[term_cleanup]], which does all three). Doing it explicitly is still good practice: it is visible in the code, and it works the same whether the program ends with [[sys_exit]] or [[quit]].

The other ways out are covered for you once [[term_raw]] has run:
- **Error exits** through [[die]], [[or_die]], [[fail]] or [[quit]] restore the mode, colors, cursor and screen before exiting.
- **Ctrl+C** still sends `SIGINT`, because `term_raw` leaves signal keys on. `term_raw` installed a handler for `SIGINT`, `SIGTERM`, `SIGHUP` and `SIGQUIT` that runs the same clean-up and then ends the program by that signal, so the shell sees an ordinary Ctrl+C (`$?` = 130).
- Only a crash (or a plain [[sys_exit]] that skips `.quit`) leaves the shell without echo; type `reset` and Enter, even though you cannot see it.

To make Ctrl+C a normal key (byte 3) instead, clear `ISIG` in the terminal settings with your own `TCSETS` ioctl, or install your own `SIGINT` handler with `rt_sigaction` (syscall 13 through the generic [[sys]] macro) before calling `term_raw`; see [[term_raw#Automatic clean-up]].

### 7. End of input in raw mode
In raw mode Ctrl+D is not end of input: it arrives as byte 4. `read_key` returns -1 only when stdin really closes (for example when the terminal window is closed).

## Variations

- **Animation without waiting for keys:** call [[sys_poll]] with a timeout (say 100 ms) before each `read_key`. On 0 (timeout), update the screen and loop; on 1, read the key.
- **The terminal size:** `sys_ioctl STDOUT, 0x5413, winsize` (`TIOCGWINSZ`) fills `struct winsize { unsigned short rows, cols, xpixel, ypixel; }`; use it to limit `row` and `col`.
- **Read a whole line in raw mode:** collect bytes into a buffer until Enter (10), handle Backspace (127) by moving back and printing `8, ' ', 8`.
- **Colours:** [[term_fg]] / [[term_bg]] with the constants in [[Terminal Colors]], or [[term_sgr]] with a number computed at run time (30-37, 40-47, 90-97, 100-107).
- **ncurses instead:** it decodes keys (`KEY_UP`), handles the terminal size and redraws only changes. [[Example - curses_demo]].

## See also
- [[Example - ansi_demo]]
- [[term_ansi.inc]]
- [[nk_term_raw]], [[nk_read_key]]
- [[Recipe - Measure Time and Sleep]]: timing for animation
