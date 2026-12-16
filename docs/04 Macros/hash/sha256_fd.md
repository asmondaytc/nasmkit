---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# sha256_fd

The SHA-256 digest of everything that can be read from an open file descriptor: `rax` = 0 or `-errno`, 32 bytes at `OUT`. For standard input and pipes.

## Syntax
```nasm
sha256_fd FD, OUT
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FD` | an open file descriptor (`STDIN` ...) | immediate, register, `qword [mem]` |
| `OUT` | address of 32 bytes for the digest | label, register, `qword [mem]` |

## Result
- `rax` = 0 and the digest at `OUT`, or `rax` = `-errno` from `read`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, the `xmm` registers, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; sha256_fd.asm - SHA-256 of standard input, printed like sha256sum
%include "hash.inc"
%include "fmt.inc"

section .bss
digest: resb SHA256_LEN
hex:    resb SHA256_HEX_LEN + 1

section .text
global _start
_start:
    sha256_fd STDIN, digest
    or_die "stdin"
    hex_encode hex, digest, SHA256_LEN
    print "%s  -\n", hex
    sys_exit 0
```
```text
$ printf 'hello\n' | ./sha256_fd
5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03  -
$ printf 'hello\n' | sha256sum
5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03  -
```

## Notes
- Reads until end of file from the current position; the descriptor stays open.
- On a terminal it waits for Ctrl-D, like `sha256sum` with no arguments.

## Under the hood
[[nk_sha256_fd]] keeps a `Sha256` context on its stack and feeds it 64 KiB pieces read into a stack buffer.

## See also
- [[sha256_file]], [[xxh64_fd]]
- [[hash.inc]]
