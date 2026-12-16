---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# print_hex

Print a 64-bit value to stdout in hexadecimal: `0x` followed by lower-case digits, zero-padded to at least `WIDTH` digits.

## Syntax
```nasm
print_hex VALUE
print_hex VALUE, WIDTH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `VALUE` | the number to print (all 64 bits) | register, immediate (signed 32-bit range, sign-extended), label, `equ` constant, `qword [mem]` |
| `WIDTH` | minimum number of hex digits; default 1; values above 16 are treated as 16 | register, immediate, `qword [mem]` |

No `rsp`-relative operands. See [[How Macro Arguments Are Passed]].

## Result
- `0x` and the digits go to stdout with one `write` system call. No newline.
- `rax` = the `write` result.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    print_hex 255               ; default width 1
    print_nl
    print_hex 255, 8            ; at least 8 digits
    print_nl
    print_hex 0
    print_nl
    mov rax, -1
    print_hex rax, 20           ; width is capped at 16
    print_nl
    lea rbx, [rel _start]
    print_hex rbx, 16           ; an address
    print_nl
    sys_exit 0
```
```text
0xff
0x000000ff
0x0
0xffffffffffffffff
0x0000000000401000
```

## Notes
- Leading zeros are dropped unless `WIDTH` asks for them. Zero prints as `0x0`. A width of 0 behaves like 1.
- `WIDTH` never truncates: a value needs up to 16 digits and always gets them. `print_hex 0x12345, 2` prints `0x12345`.
- `WIDTH` is compared unsigned and capped at 16, so 17, 100 or a negative number all mean 16.
- Digits are lower case. There is no upper-case or no-prefix variant, and no stderr variant; for stderr, see [[eprint_udec]] or call [[nk_fput_hex]] with `rdi = STDERR` yourself.
- Handy for addresses and flags: `print_hex rax, 16` shows a full pointer. Programs linked by [[Building with nkbuild|nkbuild]] are non-PIE, so code starts at `0x401000`.

## Under the hood
```nasm
    ; print_hex rax, 8  expands to:
    push STDOUT
    push rax              ; VALUE
    push 8                ; WIDTH (1 when omitted)
    pop rdx
    pop rsi
    pop rdi
    call nk_fput_hex      ; nk_fput_hex(fd, value, min_digits)
```
See [[nk_fput_hex]].

## See also
- [[print_udec]], [[print_sdec]]: decimal
- [[print_nl]]
- [[Debugging with edb and gdb]]: to inspect values without printing
