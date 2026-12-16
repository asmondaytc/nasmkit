---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_stat

Get information about a file by path, without opening it: size, type, permissions, owner, times. The kernel fills a 144-byte `struct stat` that you provide.

**Syscall:** number 4 (`SYS_stat`) · `man 2 stat` · `int stat(const char *pathname, struct stat *statbuf);`

## Syntax
```nasm
sys_stat PATH, STATBUF
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | NUL-terminated path | label, register |
| `STATBUF` | address of a `Stat_size` (144) byte buffer (`struc Stat`) to fill | label, register |

## Result
- `rax` = 0 and the buffer filled on success.
- `rax` = `-errno` on failure: `-ENOENT` (2, no such file), `-EACCES` (13, a directory on the path is not searchable), `-ENOTDIR` (20), `-ENAMETOOLONG` (36), `-ELOOP` (40, too many symbolic links), `-EFAULT` (14, bad buffer). See [[Error Handling]].

### struct stat on x86-64
`syscalls.inc` describes it as `struc Stat` (the full table with offsets and sizes is in [[File and IO Constants#struct stat]]):

| Offset | Size | Field |
|---|---|---|
| 0 | 8 | `Stat.st_dev` device |
| 8 | 8 | `Stat.st_ino` inode number |
| 16 | 8 | `Stat.st_nlink` hard link count |
| 24 | 4 | `Stat.st_mode` type and permission bits |
| 28 | 4 | `Stat.st_uid` owner |
| 32 | 4 | `Stat.st_gid` group |
| 40 | 8 | `Stat.st_rdev` device (special files) |
| 48 | 8 | `Stat.st_size` size in bytes |
| 56 | 8 | `Stat.st_blksize` preferred I/O block size |
| 64 | 8 | `Stat.st_blocks` 512-byte blocks allocated |
| 72 | 8 + 8 | `Stat.st_atime`, `Stat.st_atime_nsec` last access |
| 88 | 8 + 8 | `Stat.st_mtime`, `Stat.st_mtime_nsec` last modification |
| 104 | 8 + 8 | `Stat.st_ctime`, `Stat.st_ctime_nsec` last status change |

`Stat_size` is 144. Note that `st_nlink` is 8 bytes on x86-64, which puts `st_mode` at 24, unlike 32-bit x86. The older names `STAT_SIZE` (144), `st_mode` (24) and `st_size` (48) still work.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Print the size, type and permission bits of the file named on the command line:

```nasm
%include "io.inc"

section .bss
st: resb Stat_size              ; struct stat, 144 bytes

section .text
global _start
_start:
    cmp qword [rsp], 2          ; argc
    jb .usage
    mov rbx, [rsp + 16]         ; argv[1]
    sys_stat rbx, st
    or_die "stat"

    print_lit "size: "
    print_udec qword [st + Stat.st_size]
    print_lit " bytes, type: "
    mov eax, [st + Stat.st_mode] ; st_mode is 32 bits
    and eax, S_IFMT
    cmp eax, S_IFDIR
    je .dir
    cmp eax, S_IFREG
    je .reg
    print_lit "other", 10
    jmp .done
.dir:
    print_lit "directory", 10
    jmp .done
.reg:
    print_lit "regular file", 10
.done:
    print_lit "permissions: "
    mov eax, [st + Stat.st_mode]
    and eax, 0o777
    print_hex rax, 3            ; 0o644 shows as 0x1a4
    print_nl
    sys_exit 0
.usage:
    fail "usage: sys_stat PATH"
```
```sh
printf '%0123d' 0 > data.bin       # a 123-byte file
./build/sys_stat data.bin
./build/sys_stat /tmp
./build/sys_stat /nope
```
```text
size: 123 bytes, type: regular file
permissions: 0x1b4
size: 940 bytes, type: directory
permissions: 0x1ff
stat: No such file or directory (errno 2)
```
`0x1b4` is octal 664 (`rw-rw-r--`); `0x1ff` is 777.

## Notes
- **`st_mode` is 32 bits:** read it with `mov eax, [st + Stat.st_mode]`, not a qword load ([[nklint]] warns about one). `st_size` is 64 bits.
- **File type** is `st_mode & S_IFMT`: `S_IFREG` regular file, `S_IFDIR` directory, `S_IFLNK` symbolic link, `S_IFIFO` FIFO, `S_IFSOCK` socket, `S_IFCHR` character device, `S_IFBLK` block device (all in `syscalls.inc`). [[stat_type]] gives the same as a `DT_*` number.
- **Permissions** are `st_mode & 0o7777`.
- `stat` follows symbolic links: it reports on the target. To inspect the link itself, use `lstat` (number 6) with [[sys]].
- The struct is 144 bytes. A smaller buffer gets overwritten past its end. Reserve `Stat_size` bytes: `st: resb Stat_size`.
- If you already have the file open, [[sys_fstat]] avoids a second path lookup.

## Under the hood
```nasm
    ; sys_stat rbx, st  expands to:
    sys SYS_stat, rbx, st
```

## See also
- [[sys_fstat]]: the same for an open descriptor
- [[sys_access]]: only check whether a file exists or is readable
- [[sys_lseek]]: another way to get the size of an open file
- [[File and IO Constants]]
