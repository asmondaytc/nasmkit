---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_lseek

Move the read/write position of an open file. Returns the new position, so it also tells you the current position or the file size.

**Syscall:** number 8 (`SYS_lseek`) · `man 2 lseek` · `off_t lseek(int fd, off_t offset, int whence);`

## Syntax
```nasm
sys_lseek FD, OFFSET, WHENCE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open file | register, immediate, `qword [mem]` |
| `OFFSET` | signed byte offset, measured from `WHENCE` | register, immediate (signed 32-bit), `qword [mem]` |
| `WHENCE` | `SEEK_SET` (0) from the start, `SEEK_CUR` (1) from the current position, `SEEK_END` (2) from the end | immediate |

## Result
- `rax` = the new position, in bytes from the start of the file.
- `rax` = `-errno` on failure: `-ESPIPE` (29, `FD` is a pipe, socket or terminal), `-EINVAL` (22, bad `WHENCE`, or the result would be negative), `-EBADF` (9). See [[Error Handling]]. `ESPIPE` is not defined in `syscalls.inc`.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Get the size of stdin by seeking to its end:

```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_lseek STDIN, 0, SEEK_END    ; offset of the end = file size
    jerr .cannot
    mov rbx, rax                    ; keep it: print_lit changes rax
    print_lit "size of stdin: "
    print_udec rbx
    print_nl
    sys_lseek STDIN, 0, SEEK_SET    ; rewind before reading
    sys_exit 0
.cannot:
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "cannot seek: "
    print_sdec r15
    print_nl
    sys_exit 1
```
```sh
./build/sys_lseek < data.bin     # a regular file
echo x | ./build/sys_lseek       # a pipe
```
```text
size of stdin: 123
cannot seek: -29
```

## Notes
- **Common idioms:** `sys_lseek fd, 0, SEEK_CUR` reads the current position; `sys_lseek fd, 0, SEEK_END` gives the size; `sys_lseek fd, 0, SEEK_SET` rewinds.
- **Pipes and sockets cannot seek.** Programs that must work with `cmd | prog` should read sequentially and not rely on lseek.
- **Offsets larger than 2 GiB** must be in a register: immediates are signed 32-bit.
- Seeking past the end is allowed. A write there leaves a "hole" that reads back as zero bytes.
- With `O_APPEND`, every write goes to the end regardless of the position.

## Under the hood
```nasm
    ; sys_lseek STDIN, 0, SEEK_END  expands to:
    sys SYS_lseek, 0, 0, 2
```

## See also
- [[sys_fstat]]: size without moving the position
- [[sys_read]], [[sys_write]]
- [[File and IO Constants]]: `SEEK_*`
