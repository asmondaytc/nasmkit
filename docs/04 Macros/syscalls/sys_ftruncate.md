---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_ftruncate

Set the size of an open file: cut it short or extend it with zero bytes.

**Syscall:** number 77 (`SYS_ftruncate`) · `man 2 ftruncate` · `int ftruncate(int fd, off_t length);`

## Syntax
```nasm
sys_ftruncate FD, LENGTH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | a descriptor of a regular file opened for writing | register, immediate, `qword [mem]` |
| `LENGTH` | the new size in bytes | register, immediate |

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-EINVAL` (22, negative length, or not a regular file, or not opened for writing), `-EBADF` (9), `-EFBIG` (27), `-EPERM` (1). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Grow a file to 1000 bytes, then cut it to 4:

```nasm
%include "io.inc"

cstr path, "/tmp/nk_ftruncate_demo.txt"

section .bss
st: resb Stat_size

section .text
global _start
_start:
    sys_open path, O_RDWR | O_CREAT | O_TRUNC, 0600o
    or_die "open"
    mov rbx, rax
    sys_write rbx, "some text", 9
    sys_ftruncate rbx, 1000         ; grow: the new bytes read as 0
    or_die "ftruncate"
    sys_fstat rbx, st
    print_lit "after ftruncate 1000: "
    print_udec qword [st + Stat.st_size]
    print_nl
    sys_ftruncate rbx, 4            ; shrink: keeps "some"
    sys_fstat rbx, st
    print_lit "after ftruncate 4: "
    print_udec qword [st + Stat.st_size]
    print_nl
    sys_close rbx
    sys_unlink path
    sys_exit 0
```
```text
after ftruncate 1000: 1000
after ftruncate 4: 4
```

## Notes
- **The file position does not change.** After shrinking below it, the next [[sys_write]] leaves a gap of zero bytes. [[sys_lseek]] back first if that is not what you want.
- **Extending costs no disk space** on most file systems: the zero bytes are a hole until written.
- A common use: size a file before mapping it with [[sys_mmap]] and `MAP_SHARED`; writing to a mapped page beyond the end of the file crashes with `SIGBUS`.
- `O_TRUNC` in [[sys_open]] is the usual way to empty a file when opening it.

## Under the hood
```nasm
    ; sys_ftruncate rbx, 1000  expands to:
    sys SYS_ftruncate, rbx, 1000
```

## See also
- [[sys_fstat]]: read the size
- [[sys_open]], [[sys_lseek]]
- [[sys_mmap]]
