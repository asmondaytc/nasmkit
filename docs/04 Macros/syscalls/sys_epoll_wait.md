---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_epoll_wait

Wait until descriptors in an epoll set are ready, and get an array of what happened.

**Syscall:** number 232 (`SYS_epoll_wait`) · `man 2 epoll_wait` · `int epoll_wait(int epfd, struct epoll_event *events, int maxevents, int timeout);`

## Syntax
```nasm
sys_epoll_wait EPFD, EVENTS, MAXEVENTS, TIMEOUT_MS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `EPFD` | the descriptor from [[sys_epoll_create1]] | register, `qword [mem]` |
| `EVENTS` | array that receives up to `MAXEVENTS` structures of 12 bytes | label, register |
| `MAXEVENTS` | capacity of the array; at least 1 | register, immediate |
| `TIMEOUT_MS` | milliseconds to wait: 0 = return at once, -1 = wait forever | register, immediate |

### struct epoll_event (12 bytes, `EPOLL_EVENT_SIZE`)
| Offset | Size | Field |
|---|---|---|
| 0 | 4 | `events`: bit mask, `EPOLLIN` (1), `EPOLLOUT` (4), `EPOLLERR` (8), `EPOLLHUP` (0x10), `EPOLLET` (0x80000000) |
| 4 | 8 | `data`: any 64-bit value; the kernel gives it back with each event (a descriptor, an index, a pointer) |

On x86-64 the structure is **packed**: `data` is at offset 4, not 8, and an array has entries every 12 bytes. In `.data`: `dd EPOLLIN` followed by `dq value`.

## Result
- `rax` > 0: the number of entries filled in `EVENTS`.
- `rax` = 0: the timeout expired.
- `rax` = `-errno`: `-EINTR` (4, a signal arrived), `-EBADF` (9), `-EINVAL` (22, not an epoll descriptor or `MAXEVENTS` < 1), `-EFAULT` (14). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx, r10
- **Preserves:** everything else

## Example
Time out on an empty pipe, then write and hang up, and decode the event:

```nasm
%include "io.inc"

section .data
ev: dd EPOLLIN
    dq 0

section .bss
pfd:    resd 2
events: resb EPOLL_EVENT_SIZE * 8   ; room for 8 ready descriptors

section .text
global _start
_start:
    sys_epoll_create1 EPOLL_CLOEXEC
    or_die "epoll_create1"
    mov rbx, rax
    sys_pipe pfd
    mov r12d, [pfd]                 ; read end
    mov r13d, [pfd + 4]             ; write end
    mov [ev + 4], r12               ; data = the fd itself
    sys_epoll_ctl rbx, EPOLL_CTL_ADD, r12, ev
    or_die "epoll_ctl"

    sys_epoll_wait rbx, events, 8, 100  ; nothing to read: times out
    mov r15, rax
    print_lit "before write: "
    print_sdec r15
    print_nl

    sys_write r13, "hi", 2
    sys_close r13                   ; also hang up the write end
    sys_epoll_wait rbx, events, 8, 100
    or_die "epoll_wait"
    mov r14, rax                    ; number of entries filled
    xor r15d, r15d                  ; r15 = entry index
.each:
    imul rax, r15, EPOLL_EVENT_SIZE
    lea rdi, [events + rax]
    mov r12d, [rdi]                 ; events: u32 at +0
    mov r13, [rdi + 4]              ; data:   u64 at +4
    print_lit "fd "
    print_udec r13
    print_lit ":"
    test r12d, EPOLLIN
    jz .no_in
    print_lit " EPOLLIN"
.no_in:
    test r12d, EPOLLHUP
    jz .no_hup
    print_lit " EPOLLHUP"
.no_hup:
    print_nl
    inc r15
    cmp r15, r14
    jb .each
    sys_exit 0
```
```text
before write: 0
fd 4: EPOLLIN EPOLLHUP
```
The descriptor number depends on what is already open; started from a shell it is 4 (0-2 standard, 3 the epoll instance).

## Notes
- **Entry `i` is at `EVENTS + i * 12`.** Multiply with `imul rax, rI, EPOLL_EVENT_SIZE`; the structure is packed, so the `data` qword is at +4 and not aligned.
- **Store something useful in `data`** when adding: the descriptor, or a pointer to your own per-connection record. The kernel returns it unchanged; it never tells you the descriptor otherwise.
- Ready descriptors beyond `MAXEVENTS` are reported by the next call, so a small array is fine.
- A hang-up (`EPOLLHUP`) can come together with `EPOLLIN` while unread data remains: read until [[sys_read]] returns 0, then close.

## Under the hood
```nasm
    ; sys_epoll_wait rbx, events, 8, 100  expands to:
    sys SYS_epoll_wait, rbx, events, 8, 100
```

## See also
- [[sys_epoll_create1]], [[sys_epoll_ctl]]
- [[sys_poll]], [[sys_select]]
- [[Time and Poll Constants]]
- [[Recipe - TCP Server]]
