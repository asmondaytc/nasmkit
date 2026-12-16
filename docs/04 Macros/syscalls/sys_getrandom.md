---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getrandom

Fill a buffer with random bytes from the kernel's cryptographically secure generator. Suitable for keys, tokens and seeds.

**Syscall:** number 318 (`SYS_getrandom`) · `man 2 getrandom` · `ssize_t getrandom(void *buf, size_t buflen, unsigned int flags);`

## Syntax
```nasm
sys_getrandom BUF, LEN, FLAGS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | where to store the bytes | label, register |
| `LEN` | number of bytes | register, immediate |
| `FLAGS` | 0, or an OR of `GRND_NONBLOCK` (1): fail instead of waiting, `GRND_RANDOM` (2): the old blocking pool (no longer useful) | immediate |

## Result
- `rax` = the number of bytes stored. Requests of up to 256 bytes are always filled completely once the generator is ready.
- `rax` = `-errno`: `-EAGAIN` (11, `GRND_NONBLOCK` early in boot before the generator is seeded), `-EINTR` (4, a large request interrupted by a signal), `-EFAULT` (14). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Get 16 random bytes and turn part of them into a die roll:

```nasm
%include "io.inc"

section .bss
buf: resq 2

section .text
global _start
_start:
    sys_getrandom buf, 16, 0        ; 16 random bytes
    or_die "getrandom"
    mov rbx, rax
    print_lit "got "
    print_udec rbx
    print_lit " bytes, first qword "
    print_hex qword [buf], 16
    print_nl
    mov rax, [buf + 8]              ; a die roll: 1..6
    xor edx, edx
    mov ecx, 6
    div rcx
    inc rdx
    mov rbx, rdx
    print_lit "die roll: "
    print_udec rbx
    print_nl
    sys_exit 0
```
```text
got 16 bytes, first qword 0x6ac402a8f9027201
die roll: 3
```
The hex number and the roll differ on every run.

## Notes
- **Ask for at most 256 bytes per call**, or loop: larger requests can return fewer bytes than asked for.
- Only in the first seconds after boot can the call block (or give `-EAGAIN` with `GRND_NONBLOCK`); in a running system it returns at once.
- For games and simulations, the faster [[rand]] generator is enough; seed it with [[rand_seed]], which itself uses `getrandom`.
- `div` for a range is slightly biased when 2^64 is not a multiple of the range; for 6 the bias is far below anything measurable.

## Under the hood
```nasm
    ; sys_getrandom buf, 16, 0  expands to:
    sys SYS_getrandom, buf, 16, 0
```

## See also
- [[rand_seed]], [[rand]], [[rand_range]]
- [[Syscall Numbers]]
