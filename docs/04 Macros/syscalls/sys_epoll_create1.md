---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_epoll_create1

Create an epoll instance: a kernel object that watches many descriptors and reports the ready ones. The scalable replacement for [[sys_poll]].

**Syscall:** number 291 (`SYS_epoll_create1`) · `man 2 epoll_create1` · `int epoll_create1(int flags);`

## Syntax
```nasm
sys_epoll_create1 FLAGS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FLAGS` | 0, or `EPOLL_CLOEXEC` (0x80000): close the descriptor on [[sys_execve]] | immediate |

## Result
- `rax` = a new descriptor for the epoll instance.
- `rax` = `-errno`: `-EINVAL` (22, bad flags), `-EMFILE` (24) / `-ENFILE` (23, too many open descriptors), `-ENOMEM` (12). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
Watch two pipes; only the second gets data, and its `data` value comes back:

```nasm
%include "io.inc"

section .data
ev: dd EPOLLIN                      ; struct epoll_event (12 bytes, packed)
    dq 0                            ;   +4 data: filled in below

section .bss
p1:  resd 2                         ; two pipes
p2:  resd 2
out: resb EPOLL_EVENT_SIZE * 2

section .text
global _start
_start:
    sys_epoll_create1 EPOLL_CLOEXEC
    or_die "epoll_create1"
    mov rbx, rax                    ; rbx = epoll fd
    sys_pipe p1
    sys_pipe p2
    mov r12d, [p1]                  ; read ends
    mov r13d, [p2]
    mov qword [ev + 4], 1           ; data = 1 for the first pipe
    sys_epoll_ctl rbx, EPOLL_CTL_ADD, r12, ev
    or_die "epoll_ctl"
    mov qword [ev + 4], 2           ; data = 2 for the second (copied by the kernel)
    sys_epoll_ctl rbx, EPOLL_CTL_ADD, r13, ev
    or_die "epoll_ctl"
    mov r14d, [p2 + 4]
    sys_write r14, "x", 1           ; only the second pipe has data
    sys_epoll_wait rbx, out, 2, 1000
    or_die "epoll_wait"
    mov r15, rax
    print_lit "ready: "
    print_udec r15
    print_lit ", data = "
    print_udec qword [out + 4]
    print_nl
    sys_close rbx
    sys_exit 0
```
```text
ready: 1, data = 2
```

## Notes
- **Three calls work together:** `sys_epoll_create1` once, [[sys_epoll_ctl]] to add, change or remove descriptors, [[sys_epoll_wait]] in the main loop.
- **Unlike poll, the watch list lives in the kernel**, so each wait costs time proportional to the ready descriptors, not to all watched ones. That matters from a few hundred connections on.
- Close the epoll descriptor with [[sys_close]] when done; closing a watched descriptor removes it from the set automatically (if no duplicate of it is open).
- The layout of `struct epoll_event` (12 bytes, packed) is in [[sys_epoll_ctl]].
- The older `epoll_create` (213) takes an ignored size argument; `epoll_create1` is the one to use.

## Under the hood
```nasm
    ; sys_epoll_create1 EPOLL_CLOEXEC  expands to:
    sys SYS_epoll_create1, 524288
```

## See also
- [[sys_epoll_ctl]], [[sys_epoll_wait]]
- [[sys_poll]], [[sys_select]]
- [[Time and Poll Constants]]
- [[Recipe - TCP Server]]
