---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_read

Read up to `COUNT` bytes from a file descriptor into memory: from stdin, a file, a pipe, a terminal or a socket.

**Syscall:** number 0 (`SYS_read`) · `man 2 read` · `ssize_t read(int fd, void *buf, size_t count);`

## Syntax
```nasm
sys_read FD, BUF, COUNT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | file descriptor to read from | register, immediate (`STDIN`), `qword [mem]` |
| `BUF` | address where the bytes are stored | label, register |
| `COUNT` | the most bytes to read (size of the buffer) | register, immediate, `equ` constant, `qword [mem]` |

## Result
- `rax` > 0: the number of bytes read. It can be **less than `COUNT`** even when more data will come: a terminal returns one line per read, a pipe or socket returns what has arrived so far.
- `rax` = 0: **end of file.** The file is exhausted, the pipe's writers all closed it, the socket peer closed the connection, or the user typed Ctrl+D on an empty terminal line.
- `rax` < 0: `-errno`. Common values: `-EBADF` (9, not open for reading), `-EISDIR` (21, `FD` is a directory), `-EAGAIN` (11, non-blocking descriptor with no data ready), `-EINTR` (4, a signal arrived first), `-EFAULT` (14, `BUF` is not writable memory). See [[Error Handling]].

The bytes are not NUL-terminated. Use the count in `rax`.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Count the bytes on stdin, reading until end of file:

```nasm
%include "io.inc"

%define BUFSZ 4096

section .bss
buf: resb BUFSZ

section .text
global _start
_start:
    xor ebx, ebx                ; rbx = total bytes read
.loop:
    sys_read STDIN, buf, BUFSZ
    or_die "read"
    test rax, rax
    jz .eof                     ; 0 = end of file
    add rbx, rax
    jmp .loop
.eof:
    print_lit "read "
    print_udec rbx
    print_lit " bytes", 10
    sys_exit 0
```
```sh
printf 'hello\nworld\n' | ./build/sys_read
```
```text
read 12 bytes
```

## Notes
- **0 means EOF, not "nothing yet".** A blocking read waits until at least one byte is available. Loop until `rax` is 0.
- **Test for EOF and errors separately.** `test rax, rax` then `jz .eof` and `js .error` (or [[or_die]] before the zero test, as above).
- **Save `rax` before printing.** [[print_lit]] and the other output macros overwrite `rax`. Copy the count to a preserved register (rbx, r12–r15) first.
- For reading a whole file at once, use [[read_file]]. For lines, use [[reader_init]] and [[read_line]].
- Reading a terminal in raw mode (one key at a time) is covered by [[term_raw]] and [[read_key]].

## Under the hood
```nasm
    ; sys_read STDIN, buf, BUFSZ  expands to:
    push 0
    push buf
    push 4096
    pop rdx
    pop rsi
    pop rdi
    mov eax, 0            ; SYS_read
    syscall
```

## See also
- [[sys_write]]: the reverse
- [[sys_recv]]: the socket form
- [[sys_poll]]: wait until a descriptor has data, with a timeout
- [[read_file]], [[read_line]]: higher-level reading
- [[Example - cat]], [[Example - wc]]
- [[Linux System Calls]]
