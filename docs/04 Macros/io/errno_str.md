---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# errno_str

Get the text for an error code, `No such file or directory` for `ENOENT`, to put in a message of your own. `rax` = a NUL-terminated string. The error may be given as `-errno` (what a failed system call or kit routine returns) or as a positive `errno`.

## Syntax
```nasm
errno_str ERR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ERR` | the error: `-errno` (−2) or `errno` (2) | register, immediate (`-ENOENT`, `EACCES`), `qword [mem]` |

## Result
- `rax` = the address of the message, a NUL-terminated string in read-only memory: use it with `%s`, [[print_cstr]], [[buf_str]]; never write to it or free it.
- An error number without a text (and 0) gives `Unknown error`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; errno_str.asm - an error message of your own, with the reason in it
%include "fmt.inc"

section .text
global _start
_start:
    sys_open path, O_RDONLY
    .if rax < 0                     ; signed: an error
        mov rbx, rax                ; -errno
        errno_str rbx
        eprint "cannot read %s: %s (error %d)\n", path, rax, rbx
    .endif
    errno_str EACCES                ; a positive errno works too
    eprint "EACCES means: %s\n", rax
    sys_exit 0

section .rodata
path:   db "/no/such/file", 0
```
```text
$ ./build/errno_str
cannot read /no/such/file: No such file or directory (error -2)
EACCES means: Permission denied
```

## Notes
- **Keep the code first.** The example copies `-errno` to `rbx` before `errno_str` replaces `rax`, so it can also print the number.
- The 62 texts are those of [[Errno Values]] (the same as glibc's `strerror` for them).
- [[eprint_errno]] prints the text to stderr directly; [[die]] and [[or_die]] print it and exit. `errno_str` is for everything else: a message on stdout, a line in a log, a status bar of a full-screen program, a [[buf.inc|buffer]].
- The text is shared and never changes, so it is safe from several threads.

## Under the hood
```nasm
    ; errno_str rbx  expands to:
    __nk_load_c rbx              ; rdi = ERR
    mov rax, rdi
    neg rdi                      ; -errno -> errno
    cmovs rdi, rax               ; it was positive: keep it
    call nk_errno_str
```
See [[nk_errno_str]].

## See also
- [[eprint_errno]], [[die]], [[or_die]]
- [[Errno Values]], [[Error Handling]]
- [[io.inc]]
