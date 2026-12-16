---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# eprint_udec

Print a 64-bit value to stderr as an unsigned decimal number. It is [[print_udec]] for error and diagnostic messages.

## Syntax
```nasm
eprint_udec VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `VALUE` | the number to print, read as unsigned | register, immediate (signed 32-bit range), label, `equ` constant, `qword [mem]` |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- The digits are written to stderr (fd 2) with one `write` system call. No newline.
- `rax` = the `write` result (bytes written or `-errno`).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .data
count: dq 42

section .text
global _start
_start:
    eprint_lit "warning: skipped "
    eprint_udec qword [count]   ; memory operand needs a size
    eprint_lit " lines", 10
    sys_exit 0
```
```text
warning: skipped 42 lines
```

## Notes
- Writing diagnostics to stderr keeps them out of a pipe: `prog | sort` still shows them on the terminal.
- stderr is unbuffered, as is everything nasmkit prints, so messages appear in program order.
- A memory operand needs a size: `eprint_udec qword [count]`, not `eprint_udec [count]`.
- For an errno value, [[eprint_errno]] prints the text and [[die]] prints text and number and exits.

## Under the hood
```nasm
    push STDERR           ; 2
    push VALUE
    pop rsi
    pop rdi
    call nk_fput_udec
```
See [[nk_fput_udec]].

## See also
- [[print_udec]]: same, to stdout
- [[eprint_sdec]]: signed, to stderr
- [[eprint_lit]], [[eprint_cstr]]: text to stderr
- [[Error Handling]]
