---
tags: [macro, layer/buf]
layer: "[[buf.inc]]"
---
# buf_write

Write a buffer's whole contents to a file descriptor, however many `write` calls it takes.

## Syntax
```nasm
buf_write B, FD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `B` | the address of an `NkBuf` (a `resb NkBuf_size` in `.bss`, a local, or a heap block) | label, register |
| `FD` | file descriptor: `STDOUT`, a file, a pipe, a socket | immediate, register, `qword [mem]` |

## Result
- `rax` = 0 when every byte was written, or `-errno` (the bytes before the error were written).
- The buffer is unchanged: clear it yourself, or use [[buf_flush]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; buf_write.asm - the same buffer to stdout and to a file
%include "buf.inc"
%include "file.inc"

section .bss
b:      resb NkBuf_size

section .text
global _start
_start:
    buf_print b, "line %d\n", 1
    buf_print b, "line %d\n", 2
    buf_write b, STDOUT
    print "stdout: rax = %d\n", rax
    sys_open "/tmp/buf_write.txt", O_WRONLY | O_CREAT | O_TRUNC, 0644
    or_die "open"
    mov rbx, rax
    buf_write b, rbx
    print "file: rax = %d\n", rax
    sys_close rbx
    buf_write b, 99                 ; not an open descriptor
    print "fd 99: rax = %d\n", rax
    buf_free b
    sys_exit 0
```
```text
$ ./build/buf_write
line 1
line 2
stdout: rax = 0
file: rax = 0
fd 99: rax = -9
```

## Notes
- A `write` may take only part of the data (a pipe or socket that is full, a signal arriving): `buf_write` continues with the rest, and calls interrupted by a signal (`-EINTR`) are retried. A `write` that returns 0 gives `-EIO`.
- Large outputs are written with very few system calls: building everything first and writing once is the fastest way to print a lot.
- `-EPIPE` comes back when the reader of a pipe has gone (`prog | head`); the program then also gets `SIGPIPE`, which ends it unless ignored.

## Under the hood
[[nk_buf_write]] loops on `write(fd, data + done, len - done)`.

## See also
- [[buf_flush]], [[buf_print]], [[sys_write]], [[Error Handling]], [[buf.inc]]
