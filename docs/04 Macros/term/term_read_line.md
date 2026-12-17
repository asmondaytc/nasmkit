---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# term_read_line

Let the user type a line in raw mode, with echo and Backspace, finished by Enter or cancelled by Esc. For prompts inside full-screen programs, where the terminal's own line editing is switched off.

## Syntax
```nasm
term_read_line BUF, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | where the text goes | label, register |
| `SIZE` | size of `BUF`; at most `SIZE - 1` characters are accepted. 0 or less: nothing is read or written and `rax` = -1 | register, immediate |

## Result
- Enter: `rax` = number of characters typed (0 for an empty line); `BUF` holds them, NUL-terminated.
- Esc or end of input: `rax` = -1; `BUF` holds what had been typed, NUL-terminated.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; rline.asm - ask for a name with term_read_line
%include "term_ansi.inc"
%include "fmt.inc"

section .bss
name:   resb 32

section .text
global _start
_start:
    term_raw
    or_die "term_raw"
    print "Name: "
    term_read_line name, 32
    mov rbx, rax
    term_restore
    cmp rbx, -1
    je .cancel
    print "\nhello %s (%d characters)\n", name, rbx
    sys_exit 0
.cancel:
    print "\ncancelled\n"
    sys_exit 1
```
Typing `A`, `d`, `x`, Backspace, `a`, Enter; on the terminal the `x` appears and is rubbed out (`^H ^H` is back, blank, back):
```text
Name: Adx^H ^Ha
hello Ada (3 characters)
```
Typing `Bob` then Esc:
```text
Name: Bob
cancelled
```

## Notes
- It echoes printable characters itself, because [[term_raw]] turns the terminal's echo off. Call [[term_raw]] first: in normal mode the terminal would echo everything twice and send nothing until Enter.
- Keys: printable bytes are added; Backspace (127 or 8) removes the last one; Enter (10 or 13) finishes; Esc cancels; arrows and other control keys are ignored. Once `SIZE - 1` characters are there, further characters are ignored.
- It edits at the end only (no cursor movement inside the line).
- Bytes ≥ 128 (UTF-8) are accepted, but Backspace removes one **byte**, which splits a multi-byte character.
- Show the cursor while typing ([[term_show_cursor]]) if the program hid it; `apps/todo` does that around its "New item:" prompt.

## Under the hood
A loop over [[read_keycode]] that stores and echoes bytes, and writes `BS, ' ', BS` to erase.

## See also
- [[read_keycode]], [[term_raw]], [[Application - todo]]
