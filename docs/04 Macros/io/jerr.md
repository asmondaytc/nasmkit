---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# jerr

Jump to a label if `rax` holds an error code, that is a value from -4095 to -1, which is how Linux system calls report failure.

## Syntax
```nasm
jerr LABEL
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `LABEL` | where to go on error | any jump target: a label or local label (`.fail`) |

## Result
- Jumps to `LABEL` when `rax` is in -4095..-1 (unsigned: `rax >= 0xfffffffffffff001`).
- Falls through otherwise. `rax` is unchanged either way, so at `LABEL` it still holds `-errno`.

## Registers
- **Clobbers:** flags only
- **Preserves:** every general-purpose register

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    sys_open path, O_RDONLY
    jerr .no_file               ; taken when rax is -4095..-1
    mov rbx, rax
    print_lit "opened, fd "
    print_udec rbx
    print_nl
    sys_close rbx
    sys_exit 0
.no_file:
    neg rax
    mov rbx, rax                ; errno, positive
    eprint_lit "open failed, errno "
    eprint_udec rbx
    eprint_lit 10
    sys_exit 1

section .rodata
path: db "/no/such/file", 0
```
```text
open failed, errno 2
```
2 is `ENOENT`. See [[Errno Values]].

## Notes
- `jerr` checks `rax` only. Call it straight after the system call or macro that set `rax`, before anything else overwrites it.
- **Why not `test rax, rax` / `js`?** Linux reserves exactly the values -4095..-1 for errors, and `jerr` tests exactly that range, the same test the C library uses. A result outside it is never an error, even if its top bit is set. For calls that return small non-negative numbers (file descriptors, byte counts), `js` gives the same answer and appears often in the examples.
- It works for any `nk_*` routine that returns `-errno`, such as [[read_file]], [[write_file]] and [[read_line]]. With [[read_line]], test for 0 (end of input) first.
- [[or_die]] is `jerr` plus [[die]] in one line, for errors that should end the program.

## Under the hood
```nasm
    cmp rax, -4095
    jae LABEL             ; unsigned compare
```

## See also
- [[or_die]]: die if `rax` is an error
- [[die]], [[eprint_errno]]
- [[Error Handling]]
- [[Linux System Calls]]
