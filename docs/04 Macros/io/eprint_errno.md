---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# eprint_errno

Print the text for an error code to stderr, for example `No such file or directory`. `rax` holds the error as `-errno`, as a failed system call leaves it. The program carries on.

## Syntax
```nasm
eprint_errno
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| (`rax`) | the error, as `-errno` (for example -2) | set by the failed call, or loaded with `mov rax, rbx` |

## Result
- The error text goes to stderr, with no newline and no number.
- `rax` = the `write` result. The error code is gone; save it first if you need it.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Report a failure as a warning and keep going:
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    sys_mkdir dir, 0755
    jerr .error
    print_lit "created", 10
    sys_exit 0
.error:
    mov rbx, rax                ; keep -errno: eprint_lit clobbers rax
    eprint_lit "warning: mkdir /tmp: "
    mov rax, rbx
    eprint_errno                ; "File exists", no newline
    eprint_lit 10
    sys_exit 0                  ; carry on: it is only a warning

section .rodata
dir: db "/tmp", 0
```
```text
warning: mkdir /tmp: File exists
```

## Notes
- Pass `-errno`, not `errno`. With a positive value the lookup fails and it prints `Unknown error`.
- Save the code before printing a prefix: [[eprint_lit]] is a `write` system call and replaces `rax`. The example keeps it in `rbx` and reloads it.
- 62 errno values have a text, listed in [[Errno Values]]; they cover what file, process, memory, terminal and network calls normally return. Others print `Unknown error`. Add the number yourself with `neg rax` and [[eprint_udec]] if you need it.
- To print the message and exit, use [[die]] or [[or_die]], which also print the number.

## Under the hood
```nasm
    mov rdi, rax
    neg rdi               ; positive errno
    call nk_errno_str     ; rax = pointer to a NUL-terminated message
    eprint_cstr rax
```
See [[nk_errno_str]].

## See also
- [[die]], [[or_die]]: print and exit
- [[jerr]]: branch on error
- [[eprint_cstr]]
- [[Errno Values]], [[Error Handling]]
