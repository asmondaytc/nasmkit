---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_close

Close a file descriptor, releasing the file, pipe end or socket it refers to. The number becomes free for reuse.

**Syscall:** number 3 (`SYS_close`) · `man 2 close` · `int close(int fd);`

## Syntax
```nasm
sys_close FD
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | descriptor to close | register, immediate, `qword [mem]` |

## Result
- `rax` = 0 on success.
- `rax` = `-errno` on failure: `-EBADF` (9, not an open descriptor), `-EINTR` (4), `-EIO` (5) or `-ENOSPC` (28, delayed write errors on some filesystems, such as NFS). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_dup STDOUT              ; get a spare descriptor to close
    mov rbx, rax
    sys_close rbx
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "first close:  "
    print_sdec r15
    print_nl
    sys_close rbx               ; already closed
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "second close: "
    print_sdec r15
    print_lit "  (-EBADF)", 10
    sys_exit 0
```
```text
first close:  0
second close: -9  (-EBADF)
```
The `mov r15, rax` before [[print_lit]] matters: `print_lit` is a write syscall and puts its own byte count in rax.

## Notes
- **Do not retry a failed close.** On Linux the descriptor is released even when close returns an error. Retrying can close a different file that has since been given the same number.
- **Pipes need their write end closed** for the reader to see end of file. See [[sys_pipe]].
- **Sockets:** closing the last descriptor for a TCP socket starts the connection shutdown; the peer's next read returns 0.
- After [[sys_fork]] both processes hold copies of every descriptor. Each process should close the copies it does not use.
- A descriptor stored in memory with `dd` must be loaded into a register first (`mov eax, [fd]`): `sys_close dword [fd]` does not assemble. See [[How Macro Arguments Are Passed]].
- Exiting closes everything, so short programs often skip closing.

## Under the hood
```nasm
    ; sys_close rbx  expands to:
    push rbx
    pop rdi
    mov eax, 3            ; SYS_close
    syscall
```

## See also
- [[sys_open]], [[sys_openat]], [[sys_socket]], [[sys_pipe]]: where descriptors come from
- [[sys_dup]], [[sys_dup2]]
- [[Error Handling]]
