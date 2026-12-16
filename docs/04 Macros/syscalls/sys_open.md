---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_open

Open a file by path and get a file descriptor for it. With `O_CREAT` it also creates the file.

**Syscall:** number 2 (`SYS_open`) · `man 2 open` · `int open(const char *pathname, int flags, mode_t mode);`

## Syntax
```nasm
sys_open PATH, FLAGS
sys_open PATH, FLAGS, MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | address of a NUL-terminated path, absolute or relative to the current directory | label, register |
| `FLAGS` | access mode, ORed with option flags: `O_RDONLY`, `O_WRONLY` or `O_RDWR`, plus `O_CREAT`, `O_TRUNC`, `O_APPEND`, `O_EXCL`, `O_NONBLOCK`, `O_DIRECTORY`, `O_CLOEXEC` | immediate expression (`O_WRONLY\|O_CREAT\|O_TRUNC`), register |
| `MODE` | permission bits for a newly created file. **Optional, defaults to 0.** Only used with `O_CREAT` | immediate, usually octal: `0o644`, `0o600`, `0o755` |

The flag values are in [[File and IO Constants]].

## Result
- `rax` = the new file descriptor, the lowest number not in use (3 for the first file a program opens).
- `rax` = `-errno` on failure. Common values: `-ENOENT` (2, a path component does not exist and no `O_CREAT`), `-EACCES` (13, permission denied), `-EEXIST` (17, `O_CREAT|O_EXCL` and the file exists), `-EISDIR` (21, opened a directory for writing), `-ENOTDIR` (20, a path component is not a directory), `-EMFILE` (24, too many open files), `-ENOSPC` (28), `-EROFS` (30, read-only filesystem). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Create a file, write a line, then open it again and read it back:

```nasm
%include "io.inc"

section .rodata
path: db "notes.txt", 0
text: db "first line", 10
text_len equ $ - text

section .bss
buf: resb 64

section .text
global _start
_start:
    ; create (or empty) the file, rw-r--r--
    sys_open path, O_WRONLY|O_CREAT|O_TRUNC, 0o644
    or_die "open for writing"
    mov rbx, rax
    sys_write rbx, text, text_len
    sys_close rbx

    ; read it back (mode left out: it defaults to 0, ignored without O_CREAT)
    sys_open path, O_RDONLY
    or_die "open for reading"
    mov rbx, rax
    sys_read rbx, buf, 64
    or_die "read"
    sys_write STDOUT, buf, rax
    sys_close rbx
    sys_exit 0
```
```text
first line
```
`ls -l notes.txt` then shows `-rw-r--r--`.

## Notes
- **Give a mode whenever you use `O_CREAT`.** The default `MODE` is 0, so `sys_open path, O_WRONLY|O_CREAT` creates a file with permissions `----------`. Your program can still write to it through the descriptor it got, but nobody (including you) can open it afterwards until `chmod` fixes it.
- **The umask applies:** the real permissions are `MODE & ~umask`. With the usual umask 022, `0o666` becomes `rw-r--r--`.
- **Octal in NASM:** write `0o644` (or `644o`). Plain `644` is decimal and gives nonsense permissions.
- **`PATH` must end in a 0 byte.** [[cstr]] builds such strings; a string made with `db "file"` and no `, 0` will run into whatever follows.
- `O_TRUNC` empties an existing file; without it, writing overwrites from the start and leaves any longer old tail in place.
- Close the descriptor with [[sys_close]] when done. A program that exits closes everything automatically.
- `open` is the classic call. Modern C libraries call [[sys_openat]] with `AT_FDCWD` instead; both work on x86-64.

## Under the hood
```nasm
    ; sys_open path, O_RDONLY  expands to (MODE defaulted to 0):
    sys SYS_open, path, O_RDONLY, 0
```

## See also
- [[sys_openat]]: open relative to a directory descriptor
- [[sys_close]], [[sys_read]], [[sys_write]]
- [[sys_stat]], [[sys_access]]: inspect a file without opening it
- [[read_file]], [[write_file]]: whole-file helpers
- [[File and IO Constants]]
- [[Strings - Length vs NUL-terminated]]
