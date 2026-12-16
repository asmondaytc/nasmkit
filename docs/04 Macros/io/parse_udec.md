---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# parse_udec

Read an unsigned decimal number from text: convert the run of digits `0`–`9` at `PTR` to a value, and report where the digits stopped.

## Syntax
```nasm
parse_udec PTR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PTR` | address of the first character to read | label, register, `qword [mem]` holding a pointer |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- `rax` = the value of the digits.
- `rdx` = address of the first byte that is not a digit (often the terminating 0, a space or a newline).
- **No digits at all:** `rax` = 0 and `rdx` = `PTR`. Compare `rdx` with `PTR` to tell "0" apart from "not a number".

## Registers
- **Clobbers:** rax (value), rdx (end pointer), rcx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Accept exactly one number on the command line, nothing else:
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    cmp qword [rsp], 2
    jb .usage
    mov rbx, [rsp + 16]         ; argv[1]
    parse_udec rbx
    cmp rdx, rbx                ; no digits at all?
    je .usage
    cmp byte [rdx], 0           ; anything after the digits?
    jne .usage
    mov r12, rax
    print_lit "twice that is "
    lea rax, [r12 * 2]
    print_udec rax
    print_nl
    sys_exit 0
.usage:
    fail "usage: parse_udec NUMBER"
```
```text
$ ./build/parse_udec 21
twice that is 42
$ ./build/parse_udec 21x
usage: parse_udec NUMBER
$ ./build/parse_udec 007
twice that is 14
$ ./build/parse_udec -5
usage: parse_udec NUMBER
```
The first check catches "no digits"; `cmp byte [rdx], 0` catches trailing junk such as `21x`.

## Notes
- **No overflow check.** Values above 18446744073709551615 wrap around silently (modulo 2^64): `18446744073709551616` parses as 0. If that matters, limit the number of digits (`rdx - PTR`) before trusting the value.
- No sign: `-5` and `+5` have no digits at the start, so `rax` = 0 and `rdx` = `PTR`. To accept a minus sign, test for `'-'`, parse from the next byte, and `neg rax`.
- No whitespace skipping: `" 5"` has no digits at the start.
- Leading zeros are allowed and mean nothing: `007` is 7. There is no octal or hex.
- `rdx` makes it easy to parse several numbers: after one call, skip the separator at `[rdx]` and call again with `rdx + 1`. Save `rdx` in a preserved register first, because the next macro will clobber it.
- The text does not need to be NUL-terminated; the scan stops at any non-digit byte.

## Under the hood
```nasm
    push PTR
    pop rdi
    call nk_parse_udec    ; rax = value, rdx = first non-digit
```
Each digit does `rax = rax * 10 + digit`. See [[nk_parse_udec]].

## See also
- [[print_udec]]: the reverse
- [[strlen]]
- [[fail]]: report bad input and exit
- [[Recipe - Process Command-Line Arguments]]
