---
tags: [constants]
source: include/syscalls.inc
---
# Syscall Numbers

The Linux x86-64 system call numbers defined in [[syscalls.inc]]. The kernel reads the number from `eax`; the `sys_*` macros load it for you. Use these names with the generic [[sys]] macro to make a call that has no macro of its own.

```nasm
    sys SYS_getpid              ; same as sys_getpid
```

| Name | Number | Macro | Man page |
|---|---|---|---|
| `SYS_read` | 0 | [[sys_read]] | `read(2)` |
| `SYS_write` | 1 | [[sys_write]], [[print_lit]], [[eprint_lit]] | `write(2)` |
| `SYS_open` | 2 | [[sys_open]] | `open(2)` |
| `SYS_close` | 3 | [[sys_close]] | `close(2)` |
| `SYS_stat` | 4 | [[sys_stat]] | `stat(2)` |
| `SYS_fstat` | 5 | [[sys_fstat]] | `fstat(2)` |
| `SYS_poll` | 7 | [[sys_poll]] | `poll(2)` |
| `SYS_lseek` | 8 | [[sys_lseek]] | `lseek(2)` |
| `SYS_mmap` | 9 | [[sys_mmap]], [[alloc_pages]] | `mmap(2)` |
| `SYS_munmap` | 11 | [[sys_munmap]] | `munmap(2)` |
| `SYS_brk` | 12 | [[sys_brk]] | `brk(2)` |
| `SYS_ioctl` | 16 | [[sys_ioctl]] | `ioctl(2)` |
| `SYS_access` | 21 | [[sys_access]] | `access(2)` |
| `SYS_pipe` | 22 | [[sys_pipe]] | `pipe(2)` |
| `SYS_dup` | 32 | [[sys_dup]] | `dup(2)` |
| `SYS_dup2` | 33 | [[sys_dup2]] | `dup2(2)` |
| `SYS_nanosleep` | 35 | [[sys_nanosleep]] | `nanosleep(2)` |
| `SYS_getpid` | 39 | [[sys_getpid]] | `getpid(2)` |
| `SYS_socket` | 41 | [[sys_socket]] | `socket(2)` |
| `SYS_connect` | 42 | [[sys_connect]] | `connect(2)` |
| `SYS_accept` | 43 | [[sys_accept]] | `accept(2)` |
| `SYS_sendto` | 44 | [[sys_sendto]], [[sys_send]] | `sendto(2)` |
| `SYS_recvfrom` | 45 | [[sys_recvfrom]], [[sys_recv]] | `recvfrom(2)` |
| `SYS_bind` | 49 | [[sys_bind]] | `bind(2)` |
| `SYS_listen` | 50 | [[sys_listen]] | `listen(2)` |
| `SYS_setsockopt` | 54 | [[sys_setsockopt]] | `setsockopt(2)` |
| `SYS_getsockopt` | 55 | [[sys_getsockopt]] | `getsockopt(2)` |
| `SYS_fork` | 57 | [[sys_fork]] | `fork(2)` |
| `SYS_execve` | 59 | [[sys_execve]] | `execve(2)` |
| `SYS_exit` | 60 | none (see below) | `_exit(2)` |
| `SYS_wait4` | 61 | [[sys_wait4]], [[sys_wait]] | `wait4(2)` |
| `SYS_kill` | 62 | [[sys_kill]] | `kill(2)` |
| `SYS_fcntl` | 72 | [[sys_fcntl]] | `fcntl(2)` |
| `SYS_getcwd` | 79 | [[sys_getcwd]] | `getcwd(2)` |
| `SYS_chdir` | 80 | [[sys_chdir]] | `chdir(2)` |
| `SYS_rename` | 82 | [[sys_rename]] | `rename(2)` |
| `SYS_mkdir` | 83 | [[sys_mkdir]] | `mkdir(2)` |
| `SYS_rmdir` | 84 | [[sys_rmdir]] | `rmdir(2)` |
| `SYS_unlink` | 87 | [[sys_unlink]] | `unlink(2)` |
| `SYS_gettimeofday` | 96 | [[sys_gettimeofday]] | `gettimeofday(2)` |
| `SYS_getuid` | 102 | [[sys_getuid]] | `getuid(2)` |
| `SYS_getgid` | 104 | [[sys_getgid]] | `getgid(2)` |
| `SYS_geteuid` | 107 | [[sys_geteuid]] | `geteuid(2)` |
| `SYS_getegid` | 108 | [[sys_getegid]] | `getegid(2)` |
| `SYS_clock_gettime` | 228 | [[sys_clock_gettime]] | `clock_gettime(2)` |
| `SYS_exit_group` | 231 | [[sys_exit]] | `exit_group(2)` |
| `SYS_openat` | 257 | [[sys_openat]] | `openat(2)` |
| `SYS_unlinkat` | 263 | none: `sys SYS_unlinkat, dirfd, path, flags` | `unlinkat(2)` |
| `SYS_pipe2` | 293 | [[sys_pipe2]] | `pipe2(2)` |

## Notes
- **`SYS_exit` vs `SYS_exit_group`.** [[sys_exit]] uses `exit_group` (231), which ends every thread of the process, as C's `exit` does. `SYS_exit` (60) ends only the calling thread; in a single-threaded program the two behave the same.
- **Calls without a name here.** Look the number up in the kernel table (`/usr/include/x86_64-linux-gnu/asm/unistd_64.h`, or `ausyscall --dump`), then call it through [[sys]] with a number or your own `%define`:
  ```nasm
  %define SYS_getrandom 318
      sys SYS_getrandom, buf, 16, 0       ; rax = bytes written or -errno
  ```
- Arguments go in `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` (note `r10`, not `rcx`: the `syscall` instruction overwrites `rcx`). See [[Linux System Calls]].

## See also
- [[syscalls.inc]]
- [[Linux System Calls]]
- [[Errno Values]]: what a negative result means
