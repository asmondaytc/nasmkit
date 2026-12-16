---
tags: [layer]
file: include/syscalls.inc
---
# syscalls.inc

The base layer: one macro per Linux system call, the generic [[sys]] macro for any other call, the syscall numbers and constants (`O_RDONLY`, `PROT_READ`, `AF_INET`, errno values…), and three data helpers ([[cstr]], [[print_lit]], [[eprint_lit]]). It needs no library and no libc: a program that includes only this file is linked by `ld` into a small static binary.

```nasm
%include "syscalls.inc"
```

## When to use it
- Always, directly or indirectly: every other include file includes it.
- On its own for small, dependency-free programs that talk to the kernel directly: files, processes, sockets, memory, time.
- Add [[io.inc]] as soon as you want to print numbers or check errors in one line.

## What it includes and sets
- Includes nothing.
- Sets `default rel`: plain `[label]` operands are RIP-relative. Write `default abs` after the `%include` to change it back.
- Has an include guard, so including it twice (directly and through another layer) is harmless.

## Linking
Nothing to link. `global _start` gives an `ld`-linked static binary; `global main` also works (gcc links libc but nothing else is needed). See [[Building with nkbuild#Linking rules]] and [[Program Entry - _start vs main]].

## How the macros work
- Arguments follow the C prototype in `man 2`: `sys_write FD, BUF, COUNT`.
- An argument may be a 64-bit register, a signed 32-bit immediate, a label, or a sized memory operand (`qword [fd]`), in any combination. They pass through the stack, so `sys_write rsi, rdi, rdx` is safe. See [[How Macro Arguments Are Passed]].
- The result is in `rax`. A value from -4095 to -1 is `-errno`. See [[Error Handling]].
- Every syscall macro clobbers `rax`, `rcx`, `r11` and the argument registers it loads (`rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9`, as many as it uses). See [[Clobbered Registers]].

## Macros

### Generic
| Macro | What it does |
|---|---|
| [[sys]] | any system call by number: `sys SYS_xxx, args…` |

### Files and I/O
| Macro | What it does |
|---|---|
| [[sys_read]] | read bytes from a file descriptor |
| [[sys_write]] | write bytes to a file descriptor |
| [[sys_open]] | open a file by path (flags, optional mode) |
| [[sys_openat]] | open relative to a directory descriptor or `AT_FDCWD` |
| [[sys_close]] | close a file descriptor |
| [[sys_stat]] | file information by path into a `struct stat` |
| [[sys_fstat]] | file information for an open descriptor |
| [[sys_lseek]] | move the file position |
| [[sys_ioctl]] | device control (terminal settings, window size) |
| [[sys_fcntl]] | descriptor flags (`F_GETFL`/`F_SETFL`, `O_NONBLOCK`) |
| [[sys_poll]] | wait until descriptors are ready |
| [[sys_access]] | check whether a path exists or is accessible |
| [[sys_dup]] | duplicate a descriptor |
| [[sys_dup2]] | duplicate onto a chosen descriptor number |
| [[sys_pipe]] | create a pipe |
| [[sys_pipe2]] | create a pipe with flags (`O_CLOEXEC`, `O_NONBLOCK`) |
| [[sys_pread]] | read at a file offset without moving the position |
| [[sys_pwrite]] | write at a file offset without moving the position |
| [[sys_readv]] | read into several buffers in one call |
| [[sys_writev]] | write several buffers in one call |
| [[sys_fsync]] | wait until a file's data is on the device |
| [[sys_ftruncate]] | set the size of an open file |
| [[sys_select]] | wait until descriptors are ready (`fd_set` bit sets) |
| [[sys_epoll_create1]] | create an epoll instance |
| [[sys_epoll_ctl]] | add, change or remove a descriptor in an epoll set |
| [[sys_epoll_wait]] | wait for events on an epoll set |

### File system
| Macro | What it does |
|---|---|
| [[sys_getcwd]] | current directory into a buffer |
| [[sys_chdir]] | change the current directory |
| [[sys_mkdir]] | create a directory |
| [[sys_rmdir]] | remove an empty directory |
| [[sys_unlink]] | delete a file |
| [[sys_rename]] | rename or move a file |
| [[sys_link]] | give a file a second name (a hard link) |
| [[sys_symlink]] | create a symbolic link |
| [[sys_readlink]] | read the target of a symbolic link |
| [[sys_chmod]] | change permission bits |
| [[sys_umask]] | set the file-creation mask |
| [[sys_getdents64]] | read directory entries |
| [[sys_mkdirat]] | create a directory relative to a directory descriptor |
| [[sys_fstatat]] | file information relative to a directory descriptor (`AT_SYMLINK_NOFOLLOW`) |
| [[sys_unlinkat]] | remove a file or (`AT_REMOVEDIR`) a directory relative to a directory descriptor |
| [[sys_faccessat]] | check access relative to a directory descriptor |

### Memory
| Macro | What it does |
|---|---|
| [[sys_mmap]] | map memory or a file |
| [[sys_munmap]] | release a mapping |
| [[sys_brk]] | move the program break (heap end) |
| [[alloc_pages]] | anonymous read/write memory in one line |
| [[sys_mprotect]] | change page access rights |
| [[sys_mremap]] | grow or shrink a mapping |
| [[sys_madvise]] | usage hints; `MADV_DONTNEED` frees pages |
| [[sys_mincore]] | which pages are resident |

### Processes
| Macro | What it does |
|---|---|
| [[sys_exit]] | end the program (all threads) with a status |
| [[sys_exit_thread]] | end only the calling thread |
| [[sys_getpid]] | process ID |
| [[sys_getppid]] | parent's process ID |
| [[sys_fork]] | create a child process |
| [[sys_execve]] | replace the process with another program |
| [[sys_wait4]] | wait for a child, with options |
| [[sys_wait]] | wait for any child |
| [[sys_waitid]] | wait for a child, result in a `siginfo_t` |
| [[sys_kill]] | send a signal |
| [[sys_getuid]] | real user ID |
| [[sys_geteuid]] | effective user ID |
| [[sys_getgid]] | real group ID |
| [[sys_getegid]] | effective group ID |
| [[sys_setsid]] | start a new session (detach from the terminal) |
| [[sys_sched_yield]] | let other threads run first |

### Time
| Macro | What it does |
|---|---|
| [[sys_nanosleep]] | sleep for a `timespec` |
| [[sys_clock_gettime]] | read a clock (`CLOCK_REALTIME`, `CLOCK_MONOTONIC`) |
| [[sys_gettimeofday]] | wall-clock time as a `timeval` |
| [[sys_clock_nanosleep]] | sleep on a chosen clock, relative or until a deadline |
| [[sys_getrandom]] | secure random bytes |

### Sockets
| Macro | What it does |
|---|---|
| [[sys_socket]] | create a socket |
| [[sys_connect]] | connect to an address |
| [[sys_bind]] | give a socket a local address |
| [[sys_listen]] | accept connections on a bound socket |
| [[sys_accept]] | take the next incoming connection |
| [[sys_sendto]] | send, with flags and an address |
| [[sys_recvfrom]] | receive, with flags and the sender's address |
| [[sys_send]] | send on a connected socket |
| [[sys_recv]] | receive on a connected socket |
| [[sys_setsockopt]] | set a socket option (`SO_REUSEADDR`) |
| [[sys_getsockopt]] | read a socket option |

### Data helpers
| Macro | What it does |
|---|---|
| [[cstr]] | define a NUL-terminated string in `.rodata` (and `name_len`) |
| [[print_lit]] | write a literal string to stdout |
| [[eprint_lit]] | write a literal string to stderr |

### struct stat
`struc Stat` is the `struct stat` that [[sys_stat]], [[sys_fstat]] and [[sys_fstatat]] fill, with every field at its x86-64 offset and with its real size: reserve `Stat_size` (144) bytes, read `[rbx + Stat.st_size]` (8 bytes), `[rbx + Stat.st_mode]` (4 bytes). Because the field sizes are in the struc, [[nklint]] can check that an access reads as many bytes as the field has. The fields and the `S_IF*` type bits are listed in [[File and IO Constants#struct stat]].

| Macro | What it does |
|---|---|
| [[stat_type]] | `rax` = the `DT_*` type (`DT_REG`, `DT_DIR` …) of a filled `Stat` |

## Constants
`syscalls.inc` defines all of these; each group has its own note:
- [[Syscall Numbers]]: `SYS_read` … `SYS_getrandom`
- [[File and IO Constants]]: `STDIN`/`STDOUT`/`STDERR`, `O_*`, `AT_*`, `SEEK_*`, `F_*`, `F_OK`/`R_OK`/`W_OK`/`X_OK`, `struc Stat` and `S_IF*`, `IOVEC_SIZE`, `GRND_*`
- [[Memory Constants]]: `PROT_*`, `MAP_*`, `MREMAP_MAYMOVE`, `MADV_*`
- [[Socket Constants]]: `AF_*`, `SOCK_*`, `SOL_SOCKET`, `SO_REUSEADDR`, `INADDR_*`, `htons()`
- [[Process and Signal Constants]]: `SIG*`, `WNOHANG`, `WEXITED`…, `P_*`, `CLD_*`, `siginfo_t` offsets
- [[Errno Values]]: `EPERM` … `ECONNREFUSED`
- [[Time and Poll Constants]]: `CLOCK_*`, `TIMER_ABSTIME`, `POLL*`, `FD_SETSIZE`, `EPOLL*`

## Externs
None. `syscalls.inc` never calls a library.

## Minimal program
```nasm
; l_sys.asm - syscalls.inc only: no library, no libc
%include "syscalls.inc"

cstr path, "/proc/sys/kernel/ostype"

section .bss
buf: resb 256

section .text
global _start
_start:
    print_lit "Reading /proc/sys/kernel/ostype...", 10
    sys_open path, O_RDONLY         ; rax = fd or -errno
    test rax, rax
    js .error
    mov rbx, rax                    ; rbx = fd
    sys_read rbx, buf, 256          ; rax = bytes read
    sys_write STDOUT, buf, rax
    sys_close rbx
    sys_exit 0
.error:
    eprint_lit "open failed", 10
    sys_exit 1
```
```text
Reading /proc/sys/kernel/ostype...
Linux
```

## See also
- [[Linux System Calls]]
- [[Error Handling]]
- [[io.inc]]: the next layer up
- [[Your First Program]]
