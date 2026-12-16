---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_faccessat

Check whether a path exists or may be read, written or executed, relative to a directory descriptor. The `*at` form of [[sys_access]].

**Syscall:** number 269 (`SYS_faccessat`) · `man 2 faccessat` · `int faccessat(int dirfd, const char *pathname, int mode);` (the system call has no `flags` argument)

## Syntax
```nasm
sys_faccessat DIRFD, PATH, MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DIRFD` | a directory descriptor, or `AT_FDCWD` (-100) | register, immediate |
| `PATH` | the file; relative to `DIRFD` unless absolute | label, register, `"string"` |
| `MODE` | `F_OK` (0) exists; or an OR of `R_OK` (4), `W_OK` (2), `X_OK` (1) | immediate |

## Result
- `rax` = 0 if every requested access is allowed (or, with `F_OK`, the path exists).
- `rax` = `-errno`: `-EACCES` (13, not allowed), `-ENOENT` (2, does not exist), `-EROFS` (30, `W_OK` on a read-only file system), `-ENOTDIR` (20). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Check files in `/etc` through a descriptor, and `/bin/sh` by absolute path:

```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_open "/etc", O_RDONLY | O_DIRECTORY
    or_die "open /etc"
    mov rbx, rax                    ; rbx = /etc
    sys_faccessat rbx, "passwd", R_OK
    mov r15, rax
    print_lit "/etc/passwd readable: "
    print_sdec r15
    print_nl
    sys_faccessat rbx, "no-such-file", F_OK
    mov r15, rax
    print_lit "/etc/no-such-file exists: "
    print_sdec r15
    print_lit "  (-ENOENT)", 10
    sys_faccessat AT_FDCWD, "/bin/sh", X_OK
    mov r15, rax
    print_lit "/bin/sh executable: "
    print_sdec r15
    print_nl
    sys_exit 0
```
```text
/etc/passwd readable: 0
/etc/no-such-file exists: -2  (-ENOENT)
/bin/sh executable: 0
```

## Notes
- **The check uses the real user ID**, like [[sys_access]]: it answers "may the user who started me do this?", which matters only for set-user-ID programs.
- **The answer can be stale** by the time you act on it. To read a file, just open it and handle the error.
- The C library's `faccessat` takes a fourth `flags` argument (`AT_EACCESS`, `AT_SYMLINK_NOFOLLOW`); the kernel implements that only in the newer `faccessat2` (number 439), which you can call through [[sys]].
- For root, `R_OK` and `W_OK` succeed on almost anything; `X_OK` still needs at least one execute bit.

## Under the hood
```nasm
    ; sys_faccessat rbx, "passwd", R_OK  expands to:
    sys SYS_faccessat, rbx, "passwd", 4
```

## See also
- [[sys_access]]
- [[sys_fstatat]], [[sys_openat]]
- [[File and IO Constants]]
