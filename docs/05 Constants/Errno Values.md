---
tags: [constants]
source: include/syscalls.inc, lib/io.asm
---
# Errno Values

Error numbers defined in [[syscalls.inc]]. A failed system call returns the **negative** number in `rax`: `sys_open` on a missing file gives `rax = -2` (`-ENOENT`). See [[Error Handling]].

The message column is the exact text that [[or_die]], [[die]] and [[eprint_errno]] print (it comes from the table in `lib/io.asm`, used by [[nk_errno_str]]).

| Name | Value | Message | Typical cause |
|---|---|---|---|
| `EPERM` | 1 | Operation not permitted | not allowed for this user (`kill` on another user's process) |
| `ENOENT` | 2 | No such file or directory | path does not exist |
| `ESRCH` | 3 | No such process | no process with that pid ([[sys_kill]], [[sys_wait4]]) |
| `EINTR` | 4 | Interrupted system call | a signal arrived during a blocking call; retry |
| `EIO` | 5 | Input/output error | hardware or terminal I/O failure |
| `ENXIO` | 6 | No such device or address | device or address does not exist (e.g. opening a FIFO for writing with no reader, non-blocking) |
| `E2BIG` | 7 | Argument list too long | [[sys_execve]] argument and environment list too large |
| `ENOEXEC` | 8 | Exec format error | [[sys_execve]] on a file that is not a valid executable |
| `EBADF` | 9 | Bad file descriptor | descriptor not open, or open in the wrong mode |
| `ECHILD` | 10 | No child processes | [[sys_wait4]] with no child to wait for |
| `EAGAIN` | 11 | Resource temporarily unavailable | non-blocking call would block; try again later |
| `ENOMEM` | 12 | Cannot allocate memory | `mmap`/`brk` failed |
| `EACCES` | 13 | Permission denied | file permissions forbid the access |
| `EFAULT` | 14 | Bad address | a pointer argument points outside your memory |
| `ENOTBLK` | 15 | Block device required | a block device was required |
| `EBUSY` | 16 | Device or resource busy | device or resource in use (e.g. unmounting a busy filesystem) |
| `EEXIST` | 17 | File exists | `O_CREAT \| O_EXCL`, or [[sys_mkdir]] on an existing name |
| `EXDEV` | 18 | Invalid cross-device link | [[sys_rename]] across filesystems; copy and delete instead |
| `ENODEV` | 19 | No such device | no such device, or the operation is not supported by it ([[sys_mmap]] on a terminal) |
| `ENOTDIR` | 20 | Not a directory | a path component is a file |
| `EISDIR` | 21 | Is a directory | opened a directory for writing, or read from one |
| `EINVAL` | 22 | Invalid argument | a flag or value the call does not accept |
| `ENFILE` | 23 | Too many open files in system | system-wide open file limit reached |
| `EMFILE` | 24 | Too many open files | descriptor limit reached; close some |
| `ENOTTY` | 25 | Inappropriate ioctl for device | terminal operation on something that is not a terminal ([[term_raw]] with stdin from a pipe) |
| `ETXTBSY` | 26 | Text file busy | writing to an executable that is running |
| `EFBIG` | 27 | File too large | file would exceed the maximum size |
| `ENOSPC` | 28 | No space left on device | disk full |
| `ESPIPE` | 29 | Illegal seek | [[sys_lseek]] on a pipe, socket or terminal |
| `EROFS` | 30 | Read-only file system | write access on a read-only filesystem |
| `EMLINK` | 31 | Too many links | too many hard links |
| `EPIPE` | 32 | Broken pipe | wrote to a pipe or socket whose reader closed (the process also gets `SIGPIPE`) |
| `EDOM` | 33 | Numerical argument out of domain | math argument out of domain (libm) |
| `ERANGE` | 34 | Numerical result out of range | result out of range (libm, `getcwd` buffer too small) |
| `EDEADLK` | 35 | Resource deadlock avoided | a lock would deadlock |
| `ENAMETOOLONG` | 36 | File name too long | path or path component too long |
| `ENOLCK` | 37 | No locks available | no file locks available |
| `ENOSYS` | 38 | Function not implemented | wrong syscall number |
| `ENOTEMPTY` | 39 | Directory not empty | [[sys_rmdir]] on a directory that still has entries |
| `ELOOP` | 40 | Too many levels of symbolic links | too many symbolic links while resolving a path |
| `ENOTSOCK` | 88 | Socket operation on non-socket | socket call on a descriptor that is not a socket |
| `EDESTADDRREQ` | 89 | Destination address required | send on an unconnected socket without an address |
| `EMSGSIZE` | 90 | Message too long | datagram too large to send in one piece |
| `EPROTOTYPE` | 91 | Protocol wrong type for socket | protocol does not fit the socket type |
| `ENOPROTOOPT` | 92 | Protocol not available | unknown option for [[sys_setsockopt]] / [[sys_getsockopt]] |
| `EPROTONOSUPPORT` | 93 | Protocol not supported | protocol not supported by [[sys_socket]] |
| `EOPNOTSUPP` | 95 | Operation not supported | operation not supported on this socket ([[sys_listen]] on UDP) |
| `EAFNOSUPPORT` | 97 | Address family not supported by protocol | address family not supported (wrong `sin_family`) |
| `EADDRINUSE` | 98 | Address already in use | [[sys_bind]] to a busy port; see `SO_REUSEADDR` |
| `EADDRNOTAVAIL` | 99 | Cannot assign requested address | [[sys_bind]] to an address this machine does not have |
| `ENETDOWN` | 100 | Network is down | network interface is down |
| `ENETUNREACH` | 101 | Network is unreachable | no route to that network |
| `ECONNABORTED` | 103 | Software caused connection abort | connection aborted before [[sys_accept]] returned it |
| `ECONNRESET` | 104 | Connection reset by peer | the other end closed abruptly |
| `ENOBUFS` | 105 | No buffer space available | kernel out of buffer space for the socket |
| `EISCONN` | 106 | Transport endpoint is already connected | [[sys_connect]] on an already connected socket |
| `ENOTCONN` | 107 | Transport endpoint is not connected | send/recv on a socket that is not connected |
| `ETIMEDOUT` | 110 | Connection timed out | no answer from the remote host |
| `ECONNREFUSED` | 111 | Connection refused | nothing listening on that port |
| `EHOSTUNREACH` | 113 | No route to host | no route to that host |
| `EALREADY` | 114 | Operation already in progress | a non-blocking [[sys_connect]] is already in progress |
| `EINPROGRESS` | 115 | Operation now in progress | non-blocking [[sys_connect]] started; wait with [[sys_poll]] for completion |

These 62 values have a message (the same wording as glibc's `strerror`). Any other errno prints as `Unknown error`, still followed by its number: `Unknown error (errno 61)` is `ENODATA`.

## Using them
Compare against the negated constant:
```nasm
    sys_open path, O_RDONLY
    cmp rax, -ENOENT
    je .missing                     ; not there: not an error for us
    or_die "open"                   ; any other error is fatal
```

The output format of [[or_die]] and [[die]]:
```text
cannot open /no/such/file: No such file or directory (errno 2)
```
[[eprint_errno]] prints only the message (`No such file or directory`), with no newline.

To find the name of a number not listed here: `errno 25` (from the `moreutils` package) or `grep -w 25 /usr/include/asm-generic/errno*.h`.

## See also
- [[Error Handling]]
- [[jerr]], [[or_die]], [[die]], [[eprint_errno]]
- [[nk_errno_str]] in [[libnasmkit Routines]]
