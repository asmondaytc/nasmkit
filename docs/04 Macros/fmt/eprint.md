---
tags: [macro, layer/fmt]
layer: "[[fmt.inc]]"
---
# eprint

Format text like [[print]] and write it to stderr (fd 2): the place for warnings, errors and usage messages.

## Syntax
```nasm
eprint FMT [, ARG1 ... ARG10]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FMT` | the format; all conversions, flags and escapes of [[print]] | string literal, or label/register of a NUL-terminated string |
| `ARG1`… | one 64-bit value per conversion (`%S` takes two) | register, immediate, label, `qword [mem]` |

## Result
- The text is written to stderr.
- `rax` = bytes written, or `-errno`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, xmm8–xmm15

## Example
```nasm
; eprint_ex.asm - eprint goes to stderr, print to stdout
%include "fmt.inc"

section .text
global _start
_start:
    print "result: %d\n", 42
    eprint "warning: %s is deprecated\n", old_name
    sys_exit 0

section .rodata
old_name: db "frobnicate", 0
```
Run first with stderr thrown away, then with stdout thrown away:
```text
result: 42
--- stderr only:
warning: frobnicate is deprecated
```

## Notes
- Messages on stderr still reach the terminal when stdout is redirected to a file or a pipe, which is what error messages should do.
- `eprint` does not exit. To report a failed system call and exit, [[or_die]] and [[die]] print the errno text for you; `fail "message"` prints a fixed message and exits with status 1. For a formatted message followed by an exit, use `eprint` then [[quit]] (or [[sys_exit]]).
- To print the text of an errno, use [[eprint_errno]] after `eprint` (save `rax` first: `eprint` overwrites it).

## Under the hood
`eprint` is `fprint STDERR, ...`; see [[print#Under the hood]].

## See also
- [[print]]: conversions and details
- [[fprint]], [[sprint]]
- [[Error Handling]]
