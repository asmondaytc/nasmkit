---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_fstatat

Get file information for a path relative to a directory descriptor, optionally without following a final symbolic link. The general form of [[sys_stat]].

**Syscall:** number 262 (`SYS_newfstatat`) · `man 2 fstatat` · `int fstatat(int dirfd, const char *pathname, struct stat *statbuf, int flags);`

## Syntax
```nasm
sys_fstatat DIRFD, PATH, STATBUF [, FLAGS]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DIRFD` | a directory descriptor, or `AT_FDCWD` (-100) | register, immediate |
| `PATH` | the file; relative to `DIRFD` unless absolute | label, register, `"string"` |
| `STATBUF` | address of a `Stat_size` (144) byte buffer (`struc Stat`) | label, register |
| `FLAGS` | 0 (default) or `AT_SYMLINK_NOFOLLOW` (0x100): describe a symbolic link itself, not its target | immediate |

## Result
- `rax` = 0 and the buffer filled on success. Field offsets: [[sys_stat#struct stat on x86-64]].
- `rax` = `-errno`: `-ENOENT` (2), `-ENOTDIR` (20), `-EACCES` (13), `-EBADF` (9), `-ELOOP` (40). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
`/proc/self` is a symbolic link; look at it with and without following it:

```nasm
%include "io.inc"

section .bss
st: resb Stat_size

section .text
global _start
_start:
    ; /proc/self is a symbolic link to /proc/<pid>
    sys_fstatat AT_FDCWD, "/proc/self", st, AT_SYMLINK_NOFOLLOW
    or_die "fstatat"
    mov eax, [st + Stat.st_mode]
    and eax, S_IFMT                 ; file type bits (0xF000)
    mov rbx, rax
    print_lit "with AT_SYMLINK_NOFOLLOW: "
    print_hex rbx, 4
    print_lit "  (symbolic link)", 10
    sys_fstatat AT_FDCWD, "/proc/self", st      ; flags default to 0
    or_die "fstatat"
    mov eax, [st + Stat.st_mode]
    and eax, S_IFMT
    mov rbx, rax
    print_lit "following the link:       "
    print_hex rbx, 4
    print_lit "  (directory)", 10
    sys_open "/etc", O_RDONLY | O_DIRECTORY
    or_die "open /etc"
    mov r12, rax
    sys_fstatat r12, "no-such-file", st         ; relative to /etc
    mov r15, rax
    print_lit "missing file: "
    print_sdec r15
    print_lit "  (-ENOENT)", 10
    sys_exit 0
```
```text
with AT_SYMLINK_NOFOLLOW: 0xa000  (symbolic link)
following the link:       0x4000  (directory)
missing file: -2  (-ENOENT)
```

## Notes
- **With `AT_SYMLINK_NOFOLLOW` it works like C's `lstat`**: the file type is `0xA000` (link) and `st_size` is the length of the target text.
- `sys_fstatat AT_FDCWD, PATH, BUF` is the same as [[sys_stat]].
- The kernel calls this `newfstatat`; the number is `SYS_newfstatat`, the macro uses the C name.
- The file type is `st_mode & S_IFMT` (0xF000): `S_IFREG` (0x8000) regular file, `S_IFDIR` (0x4000) directory, `S_IFLNK` (0xA000) symbolic link. [[stat_type]] gives it as a `DT_*` number.

## Under the hood
```nasm
    ; sys_fstatat AT_FDCWD, "/proc/self", st  expands to:
    sys SYS_newfstatat, -100, "/proc/self", st, 0
```

## See also
- [[sys_stat]], [[sys_fstat]]
- [[sys_openat]], [[sys_mkdirat]], [[sys_unlinkat]], [[sys_faccessat]]
- [[sys_readlink]]
- [[File and IO Constants]]
