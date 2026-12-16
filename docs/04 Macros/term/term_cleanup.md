---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_cleanup

Put the terminal back the way the program found it, in one call: the original input mode (if [[term_raw]] is active), colors and attributes reset, the cursor shown (if [[term_hide_cursor]] hid it), and the main screen (if [[term_alt_screen]] switched away from it). Safe to call at any time, any number of times.

## Syntax
```nasm
term_cleanup
```

## Parameters
None.

## Result
In this order:
1. [[term_restore]]: the saved terminal mode is applied again and forgotten (nothing happens if `term_raw` is not active).
2. `ESC [0m` is written: colors and attributes back to the default.
3. `ESC [?25h` is written if the cursor was hidden with [[term_hide_cursor]] and not shown since.
4. `ESC [?1049l` is written if [[term_alt_screen]] was used and [[term_main_screen]] not since.

The two flags in steps 3 and 4 are cleared, so a second call writes only `ESC [0m`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; full-screen setup, then one call puts everything back
%include "term_ansi.inc"

section .text
global _start
_start:
    term_alt_screen
    term_hide_cursor
    term_raw
    term_fg_bright YELLOW
    print_lit "on the alternate screen, press a key"
    read_key
    term_cleanup                ; mode, colors, cursor, screen: all restored
    print_lit "back to normal", 10
    sys_exit 0
```
Run in a terminal with `script`, pressing `k`, then checking the terminal mode; `cat -v` shows `ESC` as `^[`:
```text
^[[?1049h^[[?25l^[[93mon the alternate screen, press a key^[[0m^[[?25h^[[?1049lback to normal^M
icanon echo
```
After `term_cleanup` the terminal is back in normal mode (`icanon echo`), the cursor is visible and the text is on the main screen.

## Notes
- **You often don't need to call it.** Once [[term_raw]] has run, the same clean-up happens automatically when the program ends through [[quit]], [[die]], [[or_die]] or [[fail]], or is ended by Ctrl-C (`SIGINT`), `SIGTERM`, `SIGHUP` or `SIGQUIT`. See [[term_raw#Automatic clean-up]].
- Call it yourself on the normal exit path when you end with [[sys_exit]], and before printing a final message that should land on the normal screen (for example before [[die]] in a program that uses the alternate screen).
- It tracks the cursor and screen only through the nasmkit macros. If you hide the cursor by writing the escape sequence yourself, `term_cleanup` does not know.
- The output goes to stdout. If stdout is redirected to a file, the escape bytes go there too.

## Under the hood
```nasm
    call nk_term_cleanup
```
[[nk_term_cleanup]] is also the routine that [[term_raw]] stores in `nk_exit_hook` and calls from its signal handler. The flags are the bytes `nk_term_cursor_hidden` and `nk_term_alt` in `lib/term.asm`, set by the macros.

## See also
- [[term_restore]]: only the input mode
- [[term_raw]]: what sets up the automatic clean-up
- [[quit]]: exit with clean-up
- [[term_show_cursor]], [[term_main_screen]], [[term_reset]]
- [[Recipe - Interactive Terminal Program]]
- [[term_ansi.inc]]
