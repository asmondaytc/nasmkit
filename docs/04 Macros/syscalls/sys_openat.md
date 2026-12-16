---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_openat

Open a file whose relative path is looked up inside a directory you already have open, instead of the current directory.

**Syscall:** number 257 (`SYS_openat`) · `man 2 openat` · `int openat(int dirfd, const char *pathname, int flags, mode_t mode);`

## Syntax
```nasm
sys_openat DIRFD, PATH, FLAGS
sys_openat DIRFD, PATH, FLAGS, MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DIRFD` | descriptor of an open directory, or `AT_FDCWD` (-100) for the current directory | register, immediate, `qword [mem]` |
| `PATH` | NUL-terminated path. Relative: looked up in `DIRFD`. Absolute: `DIRFD` is ignored | label, register |
| `FLAGS` | same flags as [[sys_open]]: `O_RDONLY`, `O_WRONLY`, `O_RDWR`, `O_CREAT`, `O_TRUNC`, … | immediate expression, register |
| `MODE` | permissions for a new file. **Optional, defaults to 0.** Only used with `O_CREAT` | immediate (`0o644`) |

## Result
- `rax` = the new file descriptor.
- `rax` = `-errno` on failure: the same errors as [[sys_open]], plus `-EBADF` (9, `DIRFD` is not a valid descriptor) and `-ENOTDIR` (20, `DIRFD` is not a directory). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
Open `/etc` as a directory, then open `hostname` inside it:

```nasm
%include "io.inc"

section .rodata
dir:  db "/etc", 0
name: db "hostname", 0          ; relative: looked up inside /etc

section .bss
buf: resb 256

section .text
global _start
_start:
    sys_open dir, O_RDONLY|O_DIRECTORY
    or_die "open /etc"
    mov r12, rax                ; r12 = directory fd

    sys_openat r12, name, O_RDONLY
    or_die "openat hostname"
    mov r13, rax

    sys_read r13, buf, 256
    or_die "read"
    sys_write STDOUT, buf, rax

    sys_close r13
    sys_close r12
    sys_exit 0
```
```text
Dev-b550mk
```
(the output is this machine's host name)

## Notes
- Get a directory descriptor with `sys_open dir, O_RDONLY|O_DIRECTORY`. `O_DIRECTORY` makes the open fail with `-ENOTDIR` if the path is not a directory.
- `sys_openat AT_FDCWD, path, flags, mode` behaves exactly like [[sys_open]].
- Why use it: the directory stays the same even if it is renamed or the program changes directory with [[sys_chdir]] in the meantime, and it avoids building path strings by concatenation.
- As with [[sys_open]], give `MODE` whenever you pass `O_CREAT`: the default 0 creates a file nobody can open again.
- The fourth argument goes in r10. The macro handles that.

## Under the hood
```nasm
    ; sys_openat r12, name, O_RDONLY  expands to (MODE defaulted to 0):
    sys SYS_openat, r12, name, O_RDONLY, 0
```

## See also
- [[sys_open]]: the path-only form
- [[sys_close]]
- [[sys_chdir]], [[sys_getcwd]]
- [[File and IO Constants]]: `AT_FDCWD`, `O_*`
