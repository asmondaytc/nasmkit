---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# dir_close

Close a directory opened with [[dir_open]] or [[dir_open_at]] and free its handle (C's `closedir`).

## Syntax
```nasm
dir_close H
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `H` | the handle | register, `qword [mem]` |

## Result
- `rax` = 0, or `-errno` from `close` (the handle is freed either way).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; dir_close.asm - open and close a directory 5000 times: nothing leaks
%include "dir.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mov rbx, 5000
.again:
    dir_open "/"
    or_die "dir_open"
    dir_close rax                       ; closes the fd, frees the handle
    or_die "dir_close"
    dec rbx
    jnz .again
    ; count what is still open (0, 1, 2 and the handle that counts)
    dir_open "/proc/self/fd"
    or_die "dir_open"
    mov rbx, rax
    xor r12d, r12d
.next:
    dir_next rbx
    test rax, rax
    jz .end
    inc r12
    jmp .next
.end:
    dir_close rbx
    print "still open after 5000 dir_open/dir_close: %d\n", r12
    sys_exit 0
```
```text
still open after 5000 dir_open/dir_close: 4
```

## Notes
- After `dir_close`, the handle and the last name from [[dir_next]] are gone; do not use either again. The heap stops the program if the same handle is closed twice ([[mem_free]]).
- A program that opens directories in a loop and forgets `dir_close` runs out of file descriptors (usually after 1024) and gets `-EMFILE` from [[dir_open]].

## Under the hood
```nasm
    push H
    pop rdi
    call nk_dir_close
```
[[nk_dir_close]] closes `[H + NkDir.fd]` and gives the block back with `nk_mem_free`.

## See also
- [[dir_open]], [[dir_next]]
- [[dir.inc]]
