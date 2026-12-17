---
tags: [concept, syscall]
---
# Linux System Calls

A system call asks the Linux kernel to do something a program cannot do itself: read or write a file, open a socket, allocate memory, start a process, end the program. A program without a C library talks to the outside world **only** through system calls. [[syscalls.inc]] wraps the common ones in `sys_*` macros named after the C functions in man section 2.

## How a system call works

1. Put the call's number in `rax`.
2. Put up to six arguments in `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9`.
3. Execute the `syscall` instruction.
4. The result is in `rax`. The kernel has overwritten `rcx` and `r11`; every other register is unchanged.

The `sys_*` macros do all four steps. These two are the same:

```nasm
    sys_write STDOUT, msg, msg_len
```

```nasm
    mov edi, 1                  ; fd = STDOUT
    lea rsi, [msg]              ; buffer
    mov edx, msg_len            ; count
    mov eax, 1                  ; SYS_write
    syscall
```

(The macro loads the registers through the stack instead of with `mov`, so its arguments may be any registers; see [[How Macro Arguments Are Passed]].)

## Reading the man page

Every `sys_*` macro takes its arguments in the order of the C prototype in `man 2 NAME`:

```text
$ man 2 write
ssize_t write(int fd, const void *buf, size_t count);
```

```nasm
    sys_write fd, buf, count
```

Translate the C types like this:

| C type | In assembly |
|---|---|
| `int`, `unsigned`, `mode_t`, `pid_t` | a 32-bit value: the kernel reads only the low half of the register. Pass an immediate or a 64-bit register holding the value |
| `long`, `size_t`, `ssize_t`, `off_t` | 64-bit value |
| `const char *path` | address of a **NUL-terminated** string: use [[cstr]] |
| `void *buf`, `struct stat *` | address of memory you own (a `.bss` buffer, or memory from [[alloc_pages]]) |
| `int fds[2]` | address of 8 bytes; the kernel writes two 32-bit fds there |
| return value | in `rax`; negative = `-errno` |

The man page also lists the errors a call can return (`ERRORS` section): these are the `-errno` values you will see in `rax`.

## The result and errors

The kernel returns a single value in `rax`:

- **0 or positive**: success. What it means depends on the call: bytes read or written, a file descriptor, a process id, an address.
- **−4095 to −1**: failure, and the value is `-errno`. For example, opening a missing file returns −2, which is `-ENOENT`.

There is no separate `errno` variable without libc. Check `rax` right after the call, before any other macro overwrites it. The tools for that ([[jerr]], [[or_die]], [[eprint_errno]]) are described in [[Error Handling]].

```nasm
    sys_open path, O_RDONLY
    or_die "cannot open input"  ; prints the reason and exits 1 on failure
    mov r12, rax                ; the file descriptor
```

## Calls without a macro

[[sys]] makes any system call by number, with up to six arguments:

```nasm
    sys 111                                 ; getpgrp(): no macro, no SYS_ name
```

`SYS_*` numbers that `syscalls.inc` does not define can be written as numbers. The full x86-64 table is in `/usr/include/x86_64-linux-gnu/asm/unistd_64.h` (package `linux-libc-dev`). See [[Syscall Numbers]].

A complete program that uses `sys` for `getpgrp` (the process group), which `syscalls.inc` has no macro for:

```nasm
; pgrp.asm - a system call without its own macro
%include "io.inc"

%define SYS_getpgrp 111                     ; from unistd_64.h

section .text
global _start
_start:
    sys SYS_getpgrp                         ; getpgrp()
    or_die "getpgrp"
    mov rbx, rax
    sys_getpid
    .if rax == rbx
        print_lit "this program leads its own process group", 10
    .else
        print_lit "this program is in its shell's process group", 10
    .endif
    sys_exit 0
```

```text
this program is in its shell's process group
```

That is the output when it runs from a script. An interactive shell puts each command in a process group of its own (that is how Ctrl+C and Ctrl+Z reach only the running command), so typed at the prompt it prints the other message.

## The macros by area

| Area | Macros |
|---|---|
| file I/O | [[sys_read]], [[sys_write]], [[sys_open]], [[sys_openat]], [[sys_close]], [[sys_lseek]], [[sys_stat]], [[sys_fstat]], [[sys_ioctl]], [[sys_fcntl]], [[sys_poll]], [[sys_access]], [[sys_dup]], [[sys_dup2]], [[sys_pipe]], [[sys_pipe2]], [[sys_pread]], [[sys_pwrite]], [[sys_readv]], [[sys_writev]], [[sys_fsync]], [[sys_ftruncate]], [[stat_type]] |
| file system | [[sys_getcwd]], [[sys_chdir]], [[sys_mkdir]], [[sys_rmdir]], [[sys_unlink]], [[sys_rename]], [[sys_link]], [[sys_symlink]], [[sys_readlink]], [[sys_chmod]], [[sys_umask]] |
| relative to an open directory | [[sys_openat]], [[sys_fstatat]], [[sys_getdents64]], [[sys_mkdirat]], [[sys_unlinkat]], [[sys_faccessat]] |
| waiting for several descriptors | [[sys_poll]], [[sys_select]], [[sys_epoll_create1]], [[sys_epoll_ctl]], [[sys_epoll_wait]] |
| memory | [[sys_mmap]], [[sys_munmap]], [[sys_brk]], [[sys_mprotect]], [[sys_mremap]], [[sys_madvise]], [[sys_mincore]], [[alloc_pages]] |
| processes | [[sys_exit]], [[sys_getpid]], [[sys_fork]], [[sys_execve]], [[sys_wait4]], [[sys_wait]], [[sys_kill]], [[sys_getuid]], [[sys_geteuid]], [[sys_getgid]], [[sys_getegid]], [[sys_getppid]], [[sys_setsid]], [[sys_waitid]], [[sys_sched_yield]], [[sys_exit_thread]] |
| time | [[sys_nanosleep]], [[sys_clock_nanosleep]], [[sys_clock_gettime]], [[sys_gettimeofday]] |
| random bytes | [[sys_getrandom]] |
| sockets | [[sys_socket]], [[sys_connect]], [[sys_bind]], [[sys_listen]], [[sys_accept]], [[sys_sendto]], [[sys_recvfrom]], [[sys_send]], [[sys_recv]], [[sys_setsockopt]], [[sys_getsockopt]] |
| literal strings | [[print_lit]], [[eprint_lit]] (a `write` of bytes defined in place) |

Constants for the arguments (`O_RDONLY`, `PROT_READ`, `AF_INET`, ...) are in [[File and IO Constants]], [[Memory Constants]], [[Socket Constants]], [[Process and Signal Constants]] and [[Time and Poll Constants]].

## Things to know

- **Partial results.** `read` may return fewer bytes than asked for (a pipe, a terminal, a socket), and `write` may write fewer. Loop until done. 0 from `read` means end of file.
- **`EINTR`.** A call that waits (read from a terminal, `nanosleep`, `accept`) can return `-EINTR` when a signal arrives. Retry it.
- **Strings.** Paths must be NUL-terminated; buffers for `read`/`write` are pointer + length. See [[Strings - Length vs NUL-terminated]].
- **Exit.** [[sys_exit]] uses `exit_group`, which ends every thread of the process. That is what C's `exit` does too.
- **Buffering.** System calls are not buffered: each `print_lit` is one `write`. In a program that also uses `printf`, the two outputs can come out of order; see [[Program Entry - _start vs main#Mixing printf and print macros]].
- **Watching calls.** `strace ./build/prog` (package `strace`) lists every system call a program makes, with arguments and results. It is the fastest way to see why a call fails. `strace -e trace=open,write ./build/prog` limits it to some calls.

## See also
- [[Error Handling]]
- [[Registers and Calling Conventions]]
- [[syscalls.inc]]
- [[Syscall Numbers]]
- [[Errno Values]]
