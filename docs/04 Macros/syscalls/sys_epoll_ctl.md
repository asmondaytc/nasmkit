---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_epoll_ctl

Add a descriptor to an epoll instance, change what is watched for it, or remove it.

**Syscall:** number 233 (`SYS_epoll_ctl`) · `man 2 epoll_ctl` · `int epoll_ctl(int epfd, int op, int fd, struct epoll_event *event);`

## Syntax
```nasm
sys_epoll_ctl EPFD, OP, FD, EVENT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `EPFD` | the descriptor from [[sys_epoll_create1]] | register, `qword [mem]` |
| `OP` | `EPOLL_CTL_ADD` (1), `EPOLL_CTL_MOD` (3), `EPOLL_CTL_DEL` (2) | immediate |
| `FD` | the descriptor to watch | register, immediate |
| `EVENT` | address of a `struct epoll_event`: what to watch for and the `data` to report; 0 for `EPOLL_CTL_DEL` | label, register, 0 |

### struct epoll_event (12 bytes, `EPOLL_EVENT_SIZE`)
| Offset | Size | Field |
|---|---|---|
| 0 | 4 | `events`: bit mask, `EPOLLIN` (1), `EPOLLOUT` (4), `EPOLLERR` (8), `EPOLLHUP` (0x10), `EPOLLET` (0x80000000) |
| 4 | 8 | `data`: any 64-bit value; the kernel gives it back with each event (a descriptor, an index, a pointer) |

On x86-64 the structure is **packed**: `data` is at offset 4, not 8, and an array has entries every 12 bytes. In `.data`: `dd EPOLLIN` followed by `dq value`.

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-EEXIST` (17, ADD of a descriptor already in the set), `-ENOENT` (2, MOD or DEL of one that is not), `-EPERM` (1, `FD` is a regular file or directory, which epoll cannot watch), `-EBADF` (9), `-EINVAL` (22). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
Every operation on a pipe's read end, including the two errors:

```nasm
%include "io.inc"

section .data
ev: dd EPOLLIN                      ; events
    dq 7                            ; data: any 64-bit value you like

section .bss
pfd: resd 2

%macro show 1
    mov r15, rax
    print_lit %1
    print_sdec r15
    print_nl
%endmacro

section .text
global _start
_start:
    sys_epoll_create1 0
    or_die "epoll_create1"
    mov rbx, rax
    sys_pipe pfd
    mov r12d, [pfd]
    sys_epoll_ctl rbx, EPOLL_CTL_ADD, r12, ev
    show "ADD:        "
    sys_epoll_ctl rbx, EPOLL_CTL_ADD, r12, ev
    show "ADD again:  "             ; -EEXIST
    mov dword [ev], EPOLLIN | EPOLLET
    sys_epoll_ctl rbx, EPOLL_CTL_MOD, r12, ev
    show "MOD:        "
    sys_epoll_ctl rbx, EPOLL_CTL_DEL, r12, 0
    show "DEL:        "
    sys_epoll_ctl rbx, EPOLL_CTL_DEL, r12, 0
    show "DEL again:  "             ; -ENOENT
    sys_exit 0
```
```text
ADD:        0
ADD again:  -17
MOD:        0
DEL:        0
DEL again:  -2
```

## Notes
- **The kernel copies the event structure**: you may reuse one buffer for several calls with different `data`.
- **Regular files cannot be watched** (`-EPERM`): they are always ready. Pipes, sockets, terminals, eventfds and timerfds can.
- **`EPOLLET` (edge-triggered)** reports a descriptor only when new data arrives, not while old data is still unread; then you must read until `-EAGAIN`, so use non-blocking descriptors. Without it (level-triggered, the default) epoll behaves like poll. The value 0x80000000 does not fit a signed 32-bit immediate in a macro argument; store it with `mov dword [ev], EPOLLIN | EPOLLET` as here, or `dd` in `.data`.
- `EPOLLERR` and `EPOLLHUP` are always reported; you need not ask for them.

## Under the hood
```nasm
    ; sys_epoll_ctl rbx, EPOLL_CTL_ADD, r12, ev  expands to:
    sys SYS_epoll_ctl, rbx, 1, r12, ev
```

## See also
- [[sys_epoll_create1]], [[sys_epoll_wait]]
- [[sys_fcntl]]: `O_NONBLOCK` for edge-triggered use
- [[Time and Poll Constants]]
