---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_poll

Wait until one or more file descriptors are ready (data to read, room to write) or a timeout expires. Lets one program watch several inputs at once.

**Syscall:** number 7 (`SYS_poll`) · `man 2 poll` · `int poll(struct pollfd *fds, nfds_t nfds, int timeout);`

## Syntax
```nasm
sys_poll FDS, NFDS, TIMEOUT_MS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FDS` | address of an array of `struct pollfd` | label, register |
| `NFDS` | number of entries in the array | register, immediate |
| `TIMEOUT_MS` | how long to wait, in milliseconds. 0 = return at once, -1 = wait forever | register, immediate |

### struct pollfd (8 bytes)
| Offset | Size | Field | Meaning |
|---|---|---|---|
| 0 | 4 | `fd` | descriptor to watch; a negative value makes poll skip the entry |
| 4 | 2 | `events` | what you want: `POLLIN` (1), `POLLOUT` (4) |
| 6 | 2 | `revents` | what happened, filled in by the kernel |

`revents` can also contain bits you did not ask for: `POLLERR` 0x8, `POLLHUP` 0x10 (the other end closed), `POLLNVAL` 0x20 (`fd` is not open). Only `POLLIN` and `POLLOUT` are defined in `syscalls.inc`. See [[Time and Poll Constants]].

## Result
- `rax` > 0: the number of entries with a non-zero `revents`.
- `rax` = 0: the timeout expired and nothing was ready.
- `rax` = `-errno`: `-EINTR` (4, a signal arrived), `-EFAULT` (14, bad array address), `-EINVAL` (22, too many entries), `-ENOMEM` (12). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Wait up to one second for input on stdin:

```nasm
%include "io.inc"

section .data
pfd:                            ; struct pollfd (8 bytes)
    dd STDIN                    ;  +0 int   fd
    dw POLLIN                   ;  +4 short events  (what to wait for)
    dw 0                        ;  +6 short revents (filled in by the kernel)

section .text
global _start
_start:
    sys_poll pfd, 1, 1000       ; 1 entry, wait at most 1000 ms
    or_die "poll"
    test rax, rax
    jz .timeout                 ; 0 = no descriptor ready
    test word [pfd + 6], POLLIN
    jz .other
    print_lit "stdin is readable", 10
    sys_exit 0
.timeout:
    print_lit "timed out after 1 s", 10
    sys_exit 0
.other:
    print_lit "revents = "
    movzx eax, word [pfd + 6]
    print_hex rax
    print_nl
    sys_exit 0
```
```sh
sleep 2 | ./build/sys_poll       # nothing arrives within 1 s
echo hi | ./build/sys_poll
```
```text
timed out after 1 s
stdin is readable
```

## Notes
- **`POLLIN` includes end of file.** A closed pipe or socket, or `< /dev/null`, is "readable": the read returns 0. Check the [[sys_read]] result, not only `revents`.
- **`revents` is a 16-bit field:** test it with `test word [pfd + 6], POLLIN`. You do not need to clear it: the kernel overwrites it on every call.
- **`fd` is 32-bit:** fill it with `mov [pfd], eax` or `dd` in the data section.
- For several descriptors, lay out consecutive 8-byte entries; entry `i` is at `pfd + 8*i`.
- `-1` waits forever. Avoid that in programs that must also notice other events; use a timeout and loop.
- Pair with non-blocking descriptors ([[sys_fcntl]] `O_NONBLOCK`) so a read after poll never stalls.

## Under the hood
```nasm
    ; sys_poll pfd, 1, 1000  expands to:
    sys SYS_poll, pfd, 1, 1000
```

## See also
- [[sys_read]], [[sys_recv]]
- [[sys_fcntl]]: non-blocking mode
- [[sys_nanosleep]]: wait without watching descriptors
- [[read_key]]: terminal key input
- [[Time and Poll Constants]]
- [[Recipe - Interactive Terminal Program]]
