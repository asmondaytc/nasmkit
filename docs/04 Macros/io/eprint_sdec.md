---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# eprint_sdec

Print a 64-bit value to stderr as a signed decimal number. It is [[print_sdec]] for diagnostics.

## Syntax
```nasm
eprint_sdec VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `VALUE` | the number to print, read as signed | register, immediate, label, `equ` constant, `qword [mem]` |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- The text is written to stderr (fd 2) with one `write` system call. No newline.
- `rax` = the `write` result.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Show the raw return value of a failing system call:
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    sys_close 99                ; not open: rax = -EBADF
    mov rbx, rax                ; save it: eprint_lit is a write syscall and changes rax
    eprint_lit "close returned "
    eprint_sdec rbx
    eprint_lit 10
    sys_exit 0
```
```text
close returned -9
```
-9 is `-EBADF`. See [[Errno Values]].

## Notes
- **Save `rax` before printing a label.** [[eprint_lit]] and [[print_lit]] are `write` system calls: they overwrite `rax` with their own byte count. Without the `mov rbx, rax` above, the program prints `close returned 15`, the length of the label.
- The most negative value prints correctly, as with [[print_sdec]].

## Under the hood
```nasm
    push STDERR
    push VALUE
    pop rsi
    pop rdi
    call nk_fput_sdec
```
See [[nk_fput_sdec]].

## See also
- [[print_sdec]]: same, to stdout
- [[eprint_udec]]: unsigned, to stderr
- [[eprint_errno]]: errno as text
- [[Error Handling]], [[Clobbered Registers]]
