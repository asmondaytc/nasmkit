---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_write

Write bytes from memory to a file descriptor: stdout, stderr, a file, a pipe or a socket.

**Syscall:** number 1 (`SYS_write`) · `man 2 write` · `ssize_t write(int fd, const void *buf, size_t count);`

## Syntax
```nasm
sys_write FD, BUF, COUNT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | file descriptor to write to | register, immediate (`STDOUT`, `STDERR`), `qword [mem]` |
| `BUF` | address of the first byte | label, register |
| `COUNT` | number of bytes to write | register, immediate, `equ` constant, `qword [mem]` |

The arguments may come from any registers in any combination: `sys_write rsi, rdi, rdx` is safe. See [[How Macro Arguments Are Passed]].

## Result
- `rax` = number of bytes written, which can be **less than `COUNT`** (pipes, sockets, a full disk, a signal).
- `rax` = `-errno` on failure, for example `-EBADF` (bad descriptor) or `-EPIPE` (reader went away). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11 (destroyed by the `syscall` instruction), rdi, rsi, rdx
- **Preserves:** everything else

## Example
```nasm
%include "syscalls.inc"

section .rodata
msg:     db "Hello, world", 10
msg_len  equ $ - msg

section .text
global _start
_start:
    sys_write STDOUT, msg, msg_len
    sys_exit 0
```
```text
Hello, world
```

## Notes
- **Short writes:** for files on a normal disk a short write is rare, but on pipes and sockets it happens. Loop until everything is written. `examples/cat.asm` shows the loop, and [[write_file]] does it for you.
- For a constant string, [[print_lit]] defines the bytes and writes them in one line.
- For a zero-terminated (C) string, use [[print_cstr]], which measures the length for you.
- `COUNT` is a byte count, not a character count: UTF-8 characters can take several bytes.

## Under the hood
```nasm
    ; sys_write STDOUT, msg, msg_len  expands to:
    push 1                ; FD
    push msg              ; BUF
    push msg_len          ; COUNT
    pop rdx
    pop rsi
    pop rdi
    mov eax, 1            ; SYS_write
    syscall
```

## See also
- [[sys_read]]: the reverse
- [[print_lit]], [[eprint_lit]]: write a literal string
- [[print_cstr]]: write a NUL-terminated string
- [[write_file]]: create a file and write a whole buffer to it
- [[sys_send]]: the socket equivalent
- [[Linux System Calls]]
