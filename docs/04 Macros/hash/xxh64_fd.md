---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# xxh64_fd

The xxHash64 (seed 0) of what can be read from an open file descriptor, at most `LIMIT` bytes: `rax` = 0 or `-errno`, `rdx` = the hash. For standard input, pipes and sockets.

## Syntax
```nasm
xxh64_fd FD, LIMIT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open file descriptor (`STDIN` ...) | immediate, register, `qword [mem]` |
| `LIMIT` | at most this many bytes; -1 for everything up to the end | immediate, register, `qword [mem]` |

## Result
- `rax` = 0 and `rdx` = the hash, or `rax` = `-errno` from `read` and `rdx` = 0.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, the `xmm` registers

## Example
```nasm
; xxh64_fd.asm - fingerprint of standard input (a pipe works too)
%include "hash.inc"
%include "fmt.inc"

section .text
global _start
_start:
    xxh64_fd STDIN, -1
    or_die "stdin"
    print "%016x  -\n", rdx
    sys_exit 0
```
```text
$ printf 'hello\n' | ./xxh64_fd
e4c191d091bd8853  -
```

## Notes
- Reading starts at the descriptor's current position and moves it; the descriptor stays open.
- With a `LIMIT` the rest of a pipe stays unread.

## Under the hood
[[nk_xxh64_fd]] keeps an `Xxh64` state on its stack and reads 64 KiB pieces into a stack buffer, calling [[nk_xxh64_update]] for each (`EINTR` is retried).

## See also
- [[xxh64_file]], [[sha256_fd]]
- [[hash.inc]]
