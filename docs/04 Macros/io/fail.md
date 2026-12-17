---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# fail

Print a message and a newline to stderr, then exit with status 1. For errors that have no errno: bad usage, bad input, a failed check. Never returns.

## Syntax
```nasm
fail "message"
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `"message"` | the text to print; a newline is added | a string literal, or a `db`-style list: `"bad value", 33` |

## Result
- stderr gets the message and a newline.
- If [[term_raw]] or [[curses_start]] is active, the terminal is restored first (see [[term_cleanup]]).
- The process exits with status 1 (through `nk_exit`, then `exit_group`). Never returns.

## Registers
Does not return. It writes the message with [[eprint_lit]], then calls `nk_exit` (the routine behind [[quit]]), which runs the terminal clean-up hook if there is one and calls `exit_group`.

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    cmp qword [rsp], 1          ; argc == 1: no arguments
    jne .args
    fail "usage: fail FILE..."
.args:
    print_lit "got arguments", 10
    sys_exit 0
```
```text
$ ./build/fail
usage: fail FILE...
$ echo $?
1
$ ./build/fail a
got arguments
```

## Notes
- `rax` is ignored. If a system call failed, [[die]] or [[or_die]] give a better message, with the error text.
- The message is fixed at assembly time. For a message with a value in it, print the parts ([[eprint_lit]], [[eprint_udec]], [[eprint_cstr]]) and then `quit 1`.
- Like [[die]], it does not flush C stdio buffers in a libc program. It **does** give the terminal back first, in a full-screen program ([[term_raw]] or [[curses_start]]): mode, colors, cursor, alternate screen. That happens *before* the message is printed, so the message lands on the normal screen and stays visible.
- For a different exit status (2 is common for usage errors), write `eprint_lit "...", 10` and `quit 2`.

## Under the hood
```nasm
    ; fail "usage: fail FILE..."  expands to:
    call nk_leave_screen        ; full-screen program: give the terminal back now
    eprint_lit "usage: fail FILE...", 10
    mov edi, 1
    call nk_exit                ; terminal clean-up hook (if any), exit_group(1)
```

## See also
- [[quit]]: exit with clean-up and any status, no message
- [[die]], [[or_die]]: exit with the errno text
- [[eprint_lit]]
- [[sys_exit]]
- [[Error Handling]]
