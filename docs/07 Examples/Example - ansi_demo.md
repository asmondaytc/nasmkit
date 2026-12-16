---
tags: [example, layer/term]
source: examples/ansi_demo.asm
---
# Example - ansi_demo

A full-screen terminal program with no libraries: a coloured title bar, eight colour swatches, and a line that shows the code of each key you press. `q` quits and the terminal is put back as it was. Everything is ANSI escape sequences written with system calls, plus small routines from `libnasmkit.a`.

**Shows:** [[term_alt_screen]], [[term_clear]], [[term_hide_cursor]], colours with [[term_bg]], [[term_fg]], [[term_fg_bright]] and [[term_sgr]], [[term_bold]], [[term_reset]], cursor placement with [[term_goto]], [[term_clear_eol]], raw keyboard input with [[term_raw]], [[read_key]] and [[term_restore]].

## Build and run

```sh
make run-ansi_demo
# or
tools/nkbuild examples/ansi_demo.asm && examples/build/ansi_demo
```

It needs a real terminal: run it from a shell or with F5 in Lite XL. Press keys to see their codes; arrow keys show three codes in a row (27, 91, 65 for Up, ...) because they are escape sequences. `q` quits.

The screen looks like this (colours not shown):

```text
  nasmkit ANSI demo  -  press keys, q quits          <- white on blue, bold

 ██████  ██████  ██████  ██████  ██████  ██████  ██████  ██████   <- colours 0..7

 Last key code: 122                                   <- after pressing z
```

What the program actually writes, captured with `script` and made visible with `cat -v` (`^[` is the ESC byte), after the keys `z`, `A`, `q`:

```text
^[[?1049h^[[2J^[[H^[[?25l^[[44m^[[97m^[[1m  nasmkit ANSI demo  -  press keys, q quits  ^[[0m^[[3;2H^[[40m      ^[[0m^[[3;10H^[[41m      ^[[0m^[[3;18H^[[42m      ^[[0m^[[3;26H^[[43m      ^[[0m^[[3;34H^[[44m      ^[[0m^[[3;42H^[[45m      ^[[0m^[[3;50H^[[46m      ^[[0m^[[3;58H^[[47m      ^[[0m^[[5;2H^[[32mLast key code: ^[[0m^[[5;17H^[[K^[[93m122^[[0m^[[5;17H^[[K^[[93m65^[[0m^[[?25h^[[?1049lBye.^M
```

Captured with:

```sh
(sleep 0.3; printf 'zA'; sleep 0.2; printf 'q') | script -qfec examples/build/ansi_demo /dev/null | cat -v
```

## The source

```nasm
; ansi_demo.asm - colors, cursor control and raw key input with ANSI escapes.
; No libraries: everything is syscalls plus libnasmkit. Press q to quit.

%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start

_start:
    term_alt_screen
    term_clear
    term_hide_cursor

    ; title bar
    term_bg BLUE
    term_fg_bright WHITE
    term_bold
    print_lit "  nasmkit ANSI demo  -  press keys, q quits  "
    term_reset

    ; color swatches on row 3, colors 0..7
    xor r12d, r12d
.swatch:
    mov r13, r12
    shl r13, 3                  ; col = 2 + 8 * color
    add r13, 2
    term_goto 3, r13
    lea rax, [r12 + 40]         ; background color code
    term_sgr rax
    print_lit "      "
    term_reset
    inc r12
    cmp r12, 8
    jb .swatch

    term_goto 5, 2
    term_fg GREEN
    print_lit "Last key code: "
    term_reset

    term_raw                    ; fails harmlessly if stdin is not a tty
.loop:
    read_key
    cmp rax, -1
    je .quit
    cmp rax, 'q'
    je .quit
    mov r12, rax
    term_goto 5, 17
    term_clear_eol
    term_fg_bright YELLOW
    print_udec r12
    term_reset
    jmp .loop

.quit:
    term_restore
    term_show_cursor
    term_main_screen
    print_lit "Bye.", 10
    sys_exit 0
```

## Walkthrough

### Includes
[[term_ansi.inc]] includes [[io.inc]] and [[syscalls.inc]], so all three sets of macros are available. The `syscalls.inc` line is redundant but harmless (every include file has a guard).

### Setting up the screen
- [[term_alt_screen]] switches to the terminal's alternate screen, the one full-screen programs such as `less` and `vim` use. When the program switches back, the shell's screen reappears unchanged.
- [[term_clear]] clears the screen and moves the cursor to the top left.
- [[term_hide_cursor]] hides the blinking cursor while drawing.

### The title bar
[[term_bg]] `BLUE` and [[term_fg_bright]] `WHITE` set colours; [[term_bold]] turns on bold. These are *literal* macros: the colour is a constant, so the whole escape sequence (for example `ESC[44m`) is built at assembly time and written with one `write`. [[term_reset]] (`ESC[0m`) turns all attributes off again. The colour names are in [[Terminal Colors]].

### Colour swatches: run-time values
```nasm
    term_goto 3, r13
    lea rax, [r12 + 40]
    term_sgr rax
```
Inside the loop the column and colour are in registers, so the run-time macros are needed:
- [[term_goto]] `ROW, COL` moves the cursor; both are 1-based, like the terminal. Arguments can be registers, immediates or memory.
- [[term_sgr]] `N` writes `ESC[Nm` for any number. 40-47 are the background colours, 30-37 the foreground colours.

These call [[nk_term_goto]] and [[nk_term_sgr]], which clobber the caller-saved registers, so the loop counter lives in `r12` and the column in `r13` ([[Clobbered Registers]]).

### Raw mode and keys
[[term_raw]] switches the terminal to non-canonical mode without echo: each key press is available to `read` at once, instead of after Enter, and is not printed. [[read_key]] reads one byte and returns it in `rax`, or -1 at end of input. A key that sends several bytes (arrows, F-keys) arrives as several `read_key` results; [[Recipe - Interactive Terminal Program]] shows how to decode them.

When stdin is not a terminal, `term_raw` returns `-ENOTTY` and changes nothing; the demo ignores that, so piped input still works (with line buffering).

The key code is printed at row 5, column 17 after [[term_clear_eol]] erases the previous number.

### Cleaning up
Before exiting, the program undoes everything in reverse: [[term_restore]] puts back the terminal mode saved by `term_raw`, [[term_show_cursor]] shows the cursor and [[term_main_screen]] returns to the normal screen. ([[term_cleanup]] does all three in one line.) Skipping them and ending with a plain [[sys_exit]] would leave the shell without echo; type `reset` (blind) and Enter to fix it.

Ctrl+C still sends `SIGINT` (raw mode here keeps signal keys on), but the program does not leave a mess: [[term_raw]] installed a handler that restores the mode, shows the cursor and leaves the alternate screen, then ends the program by `SIGINT` as usual. Run under `script` with Ctrl+C typed after half a second, the last bytes written are the clean-up, and the shell gets back a normal terminal:
```text
^[[32mLast key code: ^[[0m^[[0m^[[?25h^[[?1049l
```
The same clean-up runs if the program ends through [[die]], [[or_die]], [[fail]] or [[quit]]. See [[term_raw#Automatic clean-up]].

## Things to try

1. Draw a box around the swatches with the line characters `─│┌┐└┘` (UTF-8 bytes, so `print_lit "┌"` works as-is).
2. Show the swatches in bright colours too, with `term_sgr` codes 100-107 on row 4.
3. Print the key as a character as well as a number when it is printable (32-126): write one byte from a buffer with [[sys_write]].
4. Use [[term_underline]], [[term_reverse]] and [[term_dim]] on the title.
5. Move a marker around with the arrow keys: see [[Recipe - Interactive Terminal Program]].

## See also
- [[term_ansi.inc]]: the full list of terminal macros
- [[Example - curses_demo]]: the same kind of program with ncurses
- [[Recipe - Interactive Terminal Program]]
- [[Terminal Colors]]
