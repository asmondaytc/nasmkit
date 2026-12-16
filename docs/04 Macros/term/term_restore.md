---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_restore

Put the terminal back into the mode [[term_raw]] saved: line editing and echo on again. Safe to call even if [[term_raw]] was never called or failed. To also reset colors, show the cursor and leave the alternate screen in one step, use [[term_cleanup]].

## Syntax
```nasm
term_restore
```

## Parameters
None.

## Result
- `rax` = 0 on success, or when there is nothing to restore ([[term_raw]] was not called, or failed).
- `rax` = `-errno` if the `TCSETS` ioctl fails.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; show the terminal flags in raw mode and after term_restore
%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start
_start:
    term_raw
    or_die "term_raw"           ; -ENOTTY: stdin is not a terminal
    print_lit "raw mode on", 10 ; output processing is unchanged: 10 still starts a new line
    term_restore
    or_die "term_restore"       ; rax = 0, or -errno from the ioctl
    print_lit "restored", 10
    sys_exit 0
```
In a terminal:
```text
raw mode on
restored
```
With stdin not a terminal, `term_raw` fails and `or_die` reports it:
```sh
$ ./build/term_restore < /dev/null
term_raw: Inappropriate ioctl for device (errno 25)
```
25 is `ENOTTY`.

## Notes
- Call it on the normal exit path of a program that used [[term_raw]], typically from one clean-up label that every path jumps to, together with [[term_show_cursor]], [[term_reset]] and [[term_main_screen]] (or [[term_cleanup]], which does all of them). Error exits through [[die]], [[or_die]], [[fail]] or [[quit]], and Ctrl-C, run the clean-up automatically; see [[term_raw#Automatic clean-up]].
- It restores the settings exactly as they were when [[term_raw]] ran, not "sane" defaults.
- It may be called several times; after the first, there is nothing left to restore and it returns 0. `term_raw` / `term_restore` pairs can be repeated, for example around starting a child program that needs normal input: each `term_raw` after a `term_restore` saves the current settings afresh.
- It acts on stdin (fd 0), the same descriptor [[term_raw]] changed.

## Under the hood
```nasm
    call nk_term_restore  ; ioctl(0, TCSETS, saved) if term_raw saved anything,
                          ; then forget the saved copy
```
See [[nk_term_restore]].

## See also
- [[term_raw]]: the mode it undoes, and which flags change
- [[term_cleanup]]: restore everything at once
- [[term_show_cursor]], [[term_main_screen]], [[term_reset]]
- [[Recipe - Interactive Terminal Program]]
- [[term_ansi.inc]]
