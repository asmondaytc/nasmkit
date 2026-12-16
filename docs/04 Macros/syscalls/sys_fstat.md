---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_fstat

Get information about an open file descriptor: size, type, permissions, owner, times. Same `struct stat` as [[sys_stat]].

**Syscall:** number 5 (`SYS_fstat`) · `man 2 fstat` · `int fstat(int fd, struct stat *statbuf);`

## Syntax
```nasm
sys_fstat FD, STATBUF
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open descriptor | register, immediate (`STDIN`), `qword [mem]` |
| `STATBUF` | address of a `STAT_SIZE` (144) byte buffer | label, register |

## Result
- `rax` = 0 and the buffer filled on success.
- `rax` = `-EBADF` (9) if `FD` is not open, `-EFAULT` (14) for a bad buffer. See [[Error Handling]].

The layout and field offsets (`st_mode` at 24, 32 bits; `st_size` at 48, 64 bits) are listed in [[sys_stat#struct stat on x86-64]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Report the size of whatever stdin is redirected from:

```nasm
%include "io.inc"

section .bss
st: resb STAT_SIZE

section .text
global _start
_start:
    sys_fstat STDIN, st
    or_die "fstat"
    print_lit "stdin is "
    print_udec qword [st + st_size]
    print_lit " bytes", 10
    sys_exit 0
```
```sh
./build/sys_fstat < data.bin     # data.bin is 123 bytes
```
```text
stdin is 123 bytes
```

## Notes
- The typical use is "open, fstat for the size, allocate, read" or "open, fstat, [[sys_mmap]]": see the example in [[sys_mmap]].
- `st_size` is meaningful for regular files. For pipes, terminals and sockets it is 0; check the type in `st_mode` first (`st_mode & 0o170000`, see [[sys_stat]]).
- Files in `/proc` and `/sys` report size 0 even though reading them returns data. Read them in a loop until [[sys_read]] returns 0.

## Under the hood
```nasm
    ; sys_fstat STDIN, st  expands to:
    sys SYS_fstat, 0, st
```

## See also
- [[sys_stat]]: the path form, and the full `struct stat` table
- [[sys_lseek]]: `SEEK_END` also gives the size
- [[sys_mmap]], [[read_file]]
