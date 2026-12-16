---
tags: [constants]
source: include/syscalls.inc, include/file.inc, include/dir.inc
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
[[sys_stat]] and [[sys_fstat]] fill a 144-byte `struct stat`. `syscalls.inc` names its size and the two most used fields.

| Name | Value | Meaning |
|---|---|---|
| `STAT_SIZE` | 144 | `sizeof(struct stat)`: reserve this many bytes |
| `st_mode` | 24 | offset of `st_mode` (dword): file type and permission bits |
| `st_size` | 48 | offset of `st_size` (qword): size in bytes |

The full x86-64 layout, for fields without a name in `syscalls.inc`:

| Offset | Size | Field |
|---|---|---|
| 0 | 8 | `st_dev` |
| 8 | 8 | `st_ino` |
| 16 | 8 | `st_nlink` |
| 24 | 4 | `st_mode` |
| 28 | 4 | `st_uid` |
| 32 | 4 | `st_gid` |
| 40 | 8 | `st_rdev` |
| 48 | 8 | `st_size` |
| 56 | 8 | `st_blksize` |
| 64 | 8 | `st_blocks` |
| 72 | 16 | `st_atime` (seconds, nanoseconds) |
| 88 | 16 | `st_mtime` |
| 104 | 16 | `st_ctime` |

The file type is `st_mode & 0xF000`: `0x8000` regular file, `0x4000` directory, `0xA000` symbolic link, `0x1000` FIFO, `0xC000` socket.

```nasm
section .bss
st: resb STAT_SIZE
section .text
    sys_stat path, st
    or_die "stat"
    print_udec qword [st + st_size]         ; file size in bytes
```

Do not confuse these field offsets with the `st_*` names in C: here `st_size` is the number 48, not a field access.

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
