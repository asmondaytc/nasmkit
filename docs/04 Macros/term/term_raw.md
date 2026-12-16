---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_raw

Put the terminal on stdin into key-at-a-time mode: each key press is available to [[read_key]] at once, without Enter, and typed keys are not echoed. Undo it with [[term_restore]] (or [[term_cleanup]]) before the program exits; error exits and Ctrl+C undo it for you.

## Syntax
```nasm
term_raw
```

## Parameters
None.

## Result
- `rax` = 0 on success.
- `rax` = `-errno` on failure, usually `-ENOTTY` (-25) when stdin is not a terminal (a pipe, a file, `/dev/null`). Nothing is changed in that case and the program can carry on: [[read_key]] then reads bytes from the pipe or file.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## What changes
The first `term_raw` reads the current settings with the `TCGETS` ioctl and saves them for [[term_restore]]. Every call then applies a modified copy of the saved settings with `TCSETS` (immediately):

| Setting | Effect when changed |
|---|---|
| `ICANON` off (`c_lflag`) | no line editing: input is delivered byte by byte, not a line at a time |
| `ECHO` off (`c_lflag`) | typed keys are not shown |
| `VMIN` = 1 | a `read` waits until at least 1 byte is available |
| `VTIME` = 0 | no timeout: the wait has no time limit |

Everything else stays as it was. This is not full "raw" mode like `cfmakeraw`:
- `ISIG` stays on: **Ctrl-C still sends SIGINT** and ends the program (after restoring the terminal, see below), Ctrl-Z still suspends it.
- `ICRNL` stays on: **Enter arrives as 10** (`\n`), not 13.
- `IXON` stays on: Ctrl-S and Ctrl-Q still pause and resume output.
- `OPOST` stays on: printing 10 still moves to the start of the next line, so output code needs no change.

`stty -a`, run while the mode is active, shows `-icanon -echo` with `isig icrnl ixon opost` unchanged.

## Automatic clean-up
The first successful `term_raw` also makes sure the terminal is not left broken when the program ends early:

- It sets `nk_exit_hook` to [[nk_term_cleanup]]. [[die]], [[or_die]], [[fail]] and [[quit]] call the hook before exiting, so they restore the mode, reset colors, show the cursor if [[term_hide_cursor]] hid it, and leave the alternate screen if [[term_alt_screen]] entered it.
- It installs a handler for `SIGINT` (Ctrl-C), `SIGTERM`, `SIGHUP` and `SIGQUIT` (`Ctrl-\`), but only for signals still at their default action: a handler you installed yourself, or a signal the shell set to ignore, is left alone. The handler runs the same clean-up, then ends the program **by the same signal**, so the shell sees a normal "killed by SIGINT" (`$?` = 130).

[[sys_exit]] does **not** run the hook: it is the raw system call. A crash (SIGSEGV) is not caught either; type `reset` if that happens.

## Example
A yes/no question answered with one key:
```nasm
; ask a yes/no question and take one key, no Enter needed
%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start
_start:
    term_raw
    mov rbx, rax                ; 0, or -errno (-ENOTTY when stdin is not a terminal)
    print_lit "term_raw returned "
    print_sdec rbx
    print_nl
    print_lit "Continue? [y/n] "
    read_key
    mov r12, rax
    term_restore                ; back to the shell's normal mode
    cmp r12, 'y'
    je .yes
    print_lit "no", 10
    sys_exit 1
.yes:
    print_lit "yes", 10
    sys_exit 0
```
Run in a terminal (pressing `y`):
```text
term_raw returned 0
Continue? [y/n] yes
```
With stdin from a pipe, `term_raw` fails harmlessly and `read_key` reads the pipe:
```sh
$ printf 'n' | ./build/term_raw
term_raw returned -25
Continue? [y/n] no
```

## Notes
- **Pair it with [[term_restore]]** on the normal exit path, then leave with [[sys_exit]] or [[quit]]. Error exits through [[die]], [[or_die]], [[fail]] or [[quit]], and Ctrl-C, restore the terminal automatically (see above); a plain [[sys_exit]] without `term_restore` leaves the shell without echo, and the user has to type `reset` blind.
- **Calling it again is safe.** The original settings are saved only by the first call; later calls re-apply raw mode from that saved copy, and [[term_restore]] always returns to the true original. After `term_restore`, the next `term_raw` saves afresh (useful around running another program).
- To handle Ctrl-C yourself, install your own SIGINT handler with `rt_sigaction` **before** the first `term_raw` (it then leaves SIGINT alone), or clear `ISIG` with your own `TCSETS` to receive Ctrl-C as byte 3.
- On a non-terminal, `or_die "term_raw"` prints `term_raw: Inappropriate ioctl for device (errno 25)` and exits 1.
- The saved settings are in `libnasmkit`'s `.bss`: one saved state per program.

## Under the hood
```nasm
    call nk_term_raw
```
[[nk_term_raw]] works directly on the kernel's `struct termios` (`c_lflag` at offset 12, `c_cc` at 17; `VTIME` = index 5, `VMIN` = index 6) with `ioctl(0, TCGETS)` and `ioctl(0, TCSETS)`. The signal handlers are installed with `rt_sigaction` and the flags `SA_RESETHAND | SA_NODEFER | SA_RESTORER` (x86-64 Linux refuses to deliver a signal to a handler without a restorer, even one that never returns). No libc.

## See also
- [[term_restore]]: undo it
- [[term_cleanup]]: undo it and everything else (colors, cursor, screen)
- [[read_key]]: read one key
- [[term_alt_screen]], [[term_hide_cursor]]: other full-screen setup
- [[sys_ioctl]]
- [[Recipe - Interactive Terminal Program]], [[Example - ansi_demo]]
- [[term_ansi.inc]]
