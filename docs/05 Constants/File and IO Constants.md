---
tags: [constants]
source: include/syscalls.inc, include/file.inc, include/dir.inc, include/fmt.inc, include/hash.inc
---
# File and IO Constants

Standard descriptors, `open` flags, `*at` flags, access modes, `lseek` origins, `fcntl` commands, `struct stat` offsets, `struct iovec`, `getrandom` flags ([[syscalls.inc]]), the line-reader buffer size ([[file.inc]]) and the directory entry types and walk results ([[dir.inc]]).

## Standard file descriptors
| Name | Value | Meaning |
|---|---|---|
| `STDIN` | 0 | standard input |
| `STDOUT` | 1 | standard output |
| `STDERR` | 2 | standard error |

## open flags
For [[sys_open]] and [[sys_openat]]. Pick exactly one access mode and OR in any other flags: `O_WRONLY | O_CREAT | O_TRUNC`.

| Name | Value | Meaning |
|---|---|---|
| `O_RDONLY` | 0 | open for reading only |
| `O_WRONLY` | 1 | open for writing only |
| `O_RDWR` | 2 | open for reading and writing |
| `O_CREAT` | 0x40 | create the file if it does not exist (needs the `MODE` argument) |
| `O_EXCL` | 0x80 | with `O_CREAT`: fail with `-EEXIST` if the file exists |
| `O_TRUNC` | 0x200 | empty an existing file |
| `O_APPEND` | 0x400 | every write goes to the end of the file |
| `O_NONBLOCK` | 0x800 | reads and writes return `-EAGAIN` instead of waiting |
| `O_DIRECTORY` | 0x10000 | fail with `-ENOTDIR` unless the path is a directory |
| `O_CLOEXEC` | 0x80000 | close the descriptor automatically in [[sys_execve]] |
| `AT_FDCWD` | -100 | "the current directory" as the `DIRFD` of [[sys_openat]] |

The `MODE` argument (permissions of a new file) is octal: NASM writes it as `0644o` or `0q644`. It is reduced by the process umask.

```nasm
    sys_open path, O_WRONLY | O_CREAT | O_TRUNC, 0644o
    or_die "create"
```

## *at flags
For the calls that take a directory descriptor.

| Name | Value | Meaning |
|---|---|---|
| `AT_SYMLINK_NOFOLLOW` | 0x100 | [[sys_fstatat]]: describe a symbolic link itself, not its target |
| `AT_REMOVEDIR` | 0x200 | [[sys_unlinkat]]: remove an empty directory instead of a file |

## Access modes
For [[sys_access]] and [[sys_faccessat]]. `F_OK` alone, or an OR of the others.

| Name | Value | Meaning |
|---|---|---|
| `F_OK` | 0 | the path exists |
| `X_OK` | 1 | may execute (a directory: may search) |
| `W_OK` | 2 | may write |
| `R_OK` | 4 | may read |

## lseek origins
For [[sys_lseek]].

| Name | Value | New position |
|---|---|---|
| `SEEK_SET` | 0 | `OFFSET` from the start |
| `SEEK_CUR` | 1 | current position + `OFFSET` |
| `SEEK_END` | 2 | end of file + `OFFSET` (`sys_lseek fd, 0, SEEK_END` returns the file size) |

## fcntl commands
For [[sys_fcntl]].

| Name | Value | Meaning |
|---|---|---|
| `F_GETFL` | 3 | `rax` = the descriptor's status flags (`O_*`) |
| `F_SETFL` | 4 | set status flags (`O_APPEND`, `O_NONBLOCK` can change) |

```nasm
    sys_fcntl rbx, F_GETFL, 0
    or rax, O_NONBLOCK
    sys_fcntl rbx, F_SETFL, rax     ; rbx is now non-blocking
```

## struct stat
[[sys_stat]], [[sys_fstat]] and [[sys_fstatat]] fill a 144-byte `struct stat`. `syscalls.inc` describes it as `struc Stat`, every field with its real size, so `[rbx + Stat.st_size]` is the size and [[nklint]] can check that each access reads as many bytes as the field has (a `mov eax, [rbx + Stat.st_size]` reads half of it).

| Field | Offset | Size | Meaning |
|---|---|---|---|
| `Stat.st_dev` | 0 | 8 | device of the file system |
| `Stat.st_ino` | 8 | 8 | inode number (with `st_dev`: which file this is) |
| `Stat.st_nlink` | 16 | 8 | names (hard links) the file has |
| `Stat.st_mode` | 24 | 4 | file type (`S_IFMT` bits) and permission bits |
| `Stat.st_uid` | 28 | 4 | owner |
| `Stat.st_gid` | 32 | 4 | group |
| `Stat.pad0` | 36 | 4 | (padding) |
| `Stat.st_rdev` | 40 | 8 | the device, for a device file |
| `Stat.st_size` | 48 | 8 | size in bytes (a symbolic link: the length of its target) |
| `Stat.st_blksize` | 56 | 8 | a good block size for I/O |
| `Stat.st_blocks` | 64 | 8 | 512-byte blocks really used on disk |
| `Stat.st_atime`, `Stat.st_atime_nsec` | 72, 80 | 8, 8 | last access: seconds since 1970, nanoseconds |
| `Stat.st_mtime`, `Stat.st_mtime_nsec` | 88, 96 | 8, 8 | last change of the contents |
| `Stat.st_ctime`, `Stat.st_ctime_nsec` | 104, 112 | 8, 8 | last change of the inode (owner, mode, links) |
| `Stat.unused` | 120 | 24 | (reserved) |
| `Stat_size` | 144 | | the whole struct: reserve this many bytes |

The names are those of the kernel's `asm/stat.h` (C's `<sys/stat.h>` calls the times `st_atim.tv_sec` …); `make test` checks every offset against a C program's `offsetof`.

The older names still work, and are plain numbers (so they also work in `%if`):

| Name | Value | Same as |
|---|---|---|
| `STAT_SIZE` | 144 | `Stat_size` |
| `st_mode` | 24 | `Stat.st_mode` |
| `st_size` | 48 | `Stat.st_size` |

The file type is `st_mode & S_IFMT`:

| Name | Value | Type | `DT_*` ([[dir.inc]]) |
|---|---|---|---|
| `S_IFMT` | `0o170000` | the mask of the type bits | |
| `S_IFREG` | `0o100000` | regular file | `DT_REG` (8) |
| `S_IFDIR` | `0o040000` | directory | `DT_DIR` (4) |
| `S_IFLNK` | `0o120000` | symbolic link | `DT_LNK` (10) |
| `S_IFIFO` | `0o010000` | named pipe | `DT_FIFO` (1) |
| `S_IFSOCK` | `0o140000` | Unix socket | `DT_SOCK` (12) |
| `S_IFCHR` | `0o020000` | character device | `DT_CHR` (2) |
| `S_IFBLK` | `0o060000` | block device | `DT_BLK` (6) |

`(st_mode & S_IFMT) >> 12` is the `DT_*` number of the same type; [[stat_type]] gives it.

```nasm
section .bss
st: resb Stat_size
section .text
    sys_stat path, st
    or_die "stat"
    print_udec qword [st + Stat.st_size]        ; file size in bytes
    mov eax, [st + Stat.st_mode]                ; a dword field
    and eax, S_IFMT
    .if rax == S_IFDIR
        print_lit " (a directory)"
    .endif
```

In a [[proc]], `local st:Stat_size` puts one on the stack (a buffer per call, as threads need).

## struct iovec
[[sys_readv]] and [[sys_writev]] take an array of these.

| Name | Value | Meaning |
|---|---|---|
| `IOVEC_SIZE` | 16 | `sizeof(struct iovec)`: `iov_base` (qword) at 0, `iov_len` (qword) at 8 |

```nasm
section .data
iov:    dq hello, 7                 ; entry 0: address, length
        dq name, 5                  ; entry 1 at iov + IOVEC_SIZE
```

## getrandom flags
For [[sys_getrandom]].

| Name | Value | Meaning |
|---|---|---|
| `GRND_NONBLOCK` | 1 | return `-EAGAIN` instead of waiting if the generator is not seeded yet (early boot only) |
| `GRND_RANDOM` | 2 | use the old blocking pool; no longer useful |

## Line reader
| Name | Value | Meaning |
|---|---|---|
| `NK_READER_BUFSZ` | 65536 | buffer size of an `NkReader` ([[file.inc]]); longer lines come back from [[read_line]] in pieces of this size |

## Result buffers
How much room to give a routine that writes its result into your memory:

| Name | Value | Meaning |
|---|---|---|
| `FMT_SIZE_MAX` | 16 | [[fmt_size]]: a buffer of this many bytes always holds the text (it writes at most 10 characters and a NUL: `1023.9 KiB`) |
| `SHA256_LEN` | 32 | [[sha256]], [[sha256_final]], [[sha256_fd]], [[sha256_file]]: bytes of a digest ([[hash.inc]]) |
| `SHA256_HEX_LEN` | 64 | its length as hex text; [[hex_encode]] writes that plus a NUL (65 bytes) |

## Directory entry types
Defined in [[dir.inc]]. The type of an entry, as [[dir_next]], [[dir_walk]] and [[file_type]] give it. It is the `d_type` byte of a [[sys_getdents64]] record, and also `(st_mode >> 12) & 15` of a `struct stat`.

| Name | Value | Meaning |
|---|---|---|
| `DT_UNKNOWN` | 0 | the file system did not say (`dir_next` then asks with `fstatat`) |
| `DT_FIFO` | 1 | named pipe |
| `DT_CHR` | 2 | character device (`/dev/null`, a terminal) |
| `DT_DIR` | 4 | directory |
| `DT_BLK` | 6 | block device (a disk) |
| `DT_REG` | 8 | regular file |
| `DT_LNK` | 10 | symbolic link |
| `DT_SOCK` | 12 | Unix socket |

Results of a [[dir_walk]] callback, and limits:

| Name | Value | Meaning |
|---|---|---|
| `WALK_CONTINUE` | 0 | go on (into this directory too) |
| `WALK_SKIP` | 1 | do not go into this directory |
| `WALK_STOP` | 2 | end the walk |
| `WALK_POST` | 1 | [[dir_walk]] / [[dir_walk_parallel]] flag: an after call for each directory, when all in it is done |
| `REMOVE_XDEV` | 1 | [[remove_tree]] flag: do not go into a directory on another file system |
| `PATH_MAX` | 4096 | longest path the kernel takes, with its NUL |
| `NK_WALK_MAX_DEPTH` | 512 | levels [[dir_walk]] goes down at most (one open directory per level) |
| `NkWalkEntry` | 64 bytes | the walk callback's 5th argument: `.path`, `.name`, `.dirfd`, `.depth`, `.type`, `.parent`, `.data`, `.after` (see [[dir_walk#The walk entry]]) |
| `NK_DIR_BUFSZ` | 32768 | `getdents64` buffer in each [[dir_open]] handle (`struc NkDir`: `.fd`, `.pos`, `.len`, `.buf`) |
| `O_NOFOLLOW` | 0x20000 | `open` flag: fail with `-ELOOP` if the last part of the path is a symbolic link |

## See also
- [[syscalls.inc]], [[file.inc]], [[dir.inc]]
- [[Errno Values]]
- [[sys_open]], [[sys_lseek]], [[sys_stat]]
