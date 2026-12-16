---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_main_screen

Switch the terminal back from the alternate screen to the main screen, restoring the shell's screen and the cursor position saved by [[term_alt_screen]].

**Emits:** `ESC [?1049l` (`ESC` is byte 27)

## Syntax
```nasm
term_main_screen
```

## Parameters
None.

## Result
- The escape sequence is written to stdout with one `write` system call.
- `rax` = the number of bytes written, or `-errno`.

## Registers
- **Clobbers:** rax, rcx, r11 (the `syscall` instruction), rdi, rsi, rdx
- **Also writes** the byte `nk_term_alt` in libnasmkit (to 0), which tells [[term_cleanup]] what to undo
- **Preserves:** everything else: rbx, rbp, r8–r10, r12–r15, rsp

## Example
Draw on the alternate screen for a second, then return. The same program shows both macros:
```nasm
%include "syscalls.inc"
%include "term_ansi.inc"

section .rodata
one_sec: dq 1, 0                ; struct timespec { tv_sec, tv_nsec }

section .text
global _start
_start:
    term_alt_screen             ; switch to a separate, blank screen
    term_clear
    term_goto 3, 5
    print_lit "Full-screen mode for one second..."
    sys_nanosleep one_sec, 0
    term_main_screen            ; back: the shell history reappears
    print_lit "Back on the main screen", 10
    sys_exit 0
```
Piped through `cat -v`:
```text
^[[?1049h^[[2J^[[H^[[3;5HFull-screen mode for one second...^[[?1049lBack on the main screen
```
On a terminal, the shell's screen disappears for a second and comes back unchanged, followed by the last line.

## Notes
- The alternate screen is a second screen buffer with no scrollback. Full-screen programs (`less`, `vim`, `htop`) use it so that the shell's screen is untouched when they exit.
- `ESC [?1049h` also saves the cursor position, and `ESC [?1049l` restores it. Mode 1049 is an xterm extension supported by all current Linux terminal emulators and by the Linux console.
- The alternate screen may contain old content: call [[term_clear]] after switching to it.
- **Switch back** with [[term_main_screen]] on the normal exit path, together with [[term_restore]] and [[term_show_cursor]], or use [[term_cleanup]] for all three. Once [[term_raw]] is active, error exits ([[die]], [[or_die]], [[fail]], [[quit]]) and Ctrl-C leave the alternate screen automatically, because the macros record whether it is in use. A program that crashes, or ends with a plain [[sys_exit]], leaves the terminal there; `tput rmcup` or `reset` recovers it.
- A literal, like [[print_lit]]: a direct [[sys_write]] that clobbers `rdx`.

## Under the hood
```nasm
    ; term_main_screen  expands to:
    print_lit ESC, "[?1049l"
    mov byte [nk_term_alt], 0   ; remembered for term_cleanup
```

## See also
- [[term_alt_screen]]: switch to the alternate screen
- [[term_show_cursor]], [[term_restore]], [[term_reset]]
- [[Recipe - Interactive Terminal Program]]
- [[term_ansi.inc]]
