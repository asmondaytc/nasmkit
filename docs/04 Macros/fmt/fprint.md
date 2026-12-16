---
tags: [macro, layer/fmt]
layer: "[[fmt.inc]]"
---
# fprint

Format text like [[print]] and write it to any file descriptor: a file, a pipe, a socket.

## Syntax
```nasm
fprint FD, FMT [, ARG1 ... ARG10]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | file descriptor to write to | register, immediate, `qword [mem]` |
| `FMT` | the format; everything [[print]] accepts | string literal, or label/register of a NUL-terminated string |
| `ARG1`… | one 64-bit value per conversion (`%S` takes two) | register, immediate, label, `qword [mem]` |

## Result
- The text is written to `FD`, in one `write` per 512 bytes of output.
- `rax` = bytes written, or `-errno` from the first failed `write` (for example `-EBADF` for a closed descriptor).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, xmm8–xmm15

## Example
```nasm
; fprint_ex.asm - fprint to a file opened with sys_open
%include "fmt.inc"
%include "io.inc"

cstr path, "report.txt"

section .text
global _start
_start:
    sys_open path, O_WRONLY | O_CREAT | O_TRUNC, 0644o
    or_die "cannot create report.txt"
    mov rbx, rax                ; the file descriptor
    xor r12d, r12d
.row:
    mov rax, r12
    imul rax, r12               ; square
    fprint rbx, "%3d squared is %5d\n", r12, rax
    inc r12
    cmp r12, 5
    jb .row
    sys_close rbx
    print "wrote report.txt\n"
    sys_exit 0
```
Run, then `cat report.txt`:
```text
wrote report.txt
  0 squared is     0
  1 squared is     1
  2 squared is     4
  3 squared is     9
  4 squared is    16
```

## Notes
- Keep the descriptor in a callee-saved register (`rbx`, `r12`–`r15`) or in memory: `fprint` overwrites `rax`, `rcx`, `rdx`, `rsi`, `rdi` and `r8`–`r11`.
- Writing many small pieces to a file means many `write` calls. For large output, format into memory with [[sprint]] or build lines in a buffer and write them in bigger blocks with [[sys_write]] or [[write_file]].
- On a socket, a peer that has closed the connection makes the `write` fail with `-EPIPE`, and the process also receives `SIGPIPE`, which ends it unless the signal is ignored.

## Under the hood
Same code as [[print#Under the hood]], with `FD` pushed and popped into `rdi`.

## See also
- [[print]], [[eprint]], [[sprint]]
- [[sys_open]], [[sys_close]], [[write_file]]
