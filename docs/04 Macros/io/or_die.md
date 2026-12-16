---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# or_die

Check `rax` after a call: if it holds an error (-4095..-1), print `message: <error text> (errno N)` to stderr and exit with status 1; otherwise do nothing. The usual one-line error check.

## Syntax
```nasm
or_die "message"
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `"message"` | text printed before the colon | a string literal, or a `db`-style list |
| (`rax`) | the value to check | set by the call before |

## Result
- **No error:** nothing happens; execution continues with `rax` unchanged.
- **Error:** same as [[die]]: the message goes to stderr and the process exits with status 1. Never returns.

## Registers
- **Clobbers:** flags only, when there is no error
- **Preserves:** every general-purpose register, when there is no error. In particular `rax` still holds the result (a file descriptor, a byte count, a pointer).

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    sys_open ok_path, O_RDONLY
    or_die "open /etc/hostname" ; fine: rax is a descriptor, nothing happens
    mov rbx, rax
    print_lit "first open gave fd "
    print_udec rbx
    print_nl
    sys_open bad_path, O_RDONLY
    or_die "open /nonexistent"  ; rax = -ENOENT: message and exit 1
    print_lit "not reached", 10
    sys_exit 0

section .rodata
ok_path:  db "/etc/hostname", 0
bad_path: db "/nonexistent", 0
```
```text
first open gave fd 3
open /nonexistent: No such file or directory (errno 2)
```
The exit status is 1.

## Notes
- Put `or_die` directly after the call that set `rax`. Anything in between, even a [[print_lit]], overwrites `rax`.
- It works after any call that returns `-errno` in `rax`: system call macros and `nk_*` routines such as [[read_file]] and [[write_file]]. It does not work after C library calls, which return -1 and set `errno`; check those yourself.
- [[read_line]] returns 0 at end of input, which is not an error: `or_die` lets it through.
- The check is the same unsigned compare as [[jerr]], so large positive results such as addresses pass.
- The exit skips C stdio flushing. A [[term_raw]] terminal **is** restored before the exit (mode, colors, cursor, alternate screen); see the notes in [[die]].

## Under the hood
```nasm
    ; or_die "open"  expands to:
    cmp rax, -4095
    jb ..@ok              ; not an error
    die "open"
..@ok:
```

## See also
- [[die]]: the unconditional version, with the list of known error texts
- [[jerr]]: jump instead of exit
- [[fail]]
- [[Error Handling]]
