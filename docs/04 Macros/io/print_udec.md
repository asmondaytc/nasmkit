---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# print_udec

Print a 64-bit value to stdout as an unsigned decimal number, with no padding and no newline.

## Syntax
```nasm
print_udec VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `VALUE` | the number to print, read as unsigned (0 to 18446744073709551615) | register, immediate (signed 32-bit range), label, `equ` constant, `qword [mem]` |

`VALUE` may be any register, including `rdi` or `rsi`. It may not be an `rsp`-relative operand such as `qword [rsp + 8]`: the macro pushes before it reads. See [[How Macro Arguments Are Passed]].

## Result
- The digits are written to stdout (fd 1) with one `write` system call.
- `rax` = the `write` result: the number of bytes written, or `-errno`. Most programs ignore it.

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
    print_lit "pid: "
    sys_getpid
    print_udec rax              ; a register
    print_nl
    print_udec 1234             ; an immediate
    print_nl
    mov rax, -1
    print_udec rax              ; -1 seen as unsigned: 2^64 - 1
    print_nl
    sys_exit 0
```
```text
pid: 817669
1234
18446744073709551615
```
The pid differs on each run.

## Notes
- The value is unsigned: `-1` prints as `18446744073709551615`. Use [[print_sdec]] for signed numbers.
- No newline is added. Follow with [[print_nl]] or `print_lit 10`.
- To print a 32-bit or 8-bit value, zero-extend it into a 64-bit register first: `mov eax, dword [x]` or `movzx eax, byte [b]`, then `print_udec rax`.
- The output is written immediately, unbuffered. Many small prints mean many system calls; this is fine for normal programs.
- The routine formats into one static buffer, so it is not safe to call from two threads at once.
- Keep values you need in rbx, rbp or r12–r15 across the call. See [[Clobbered Registers]].

## Under the hood
```nasm
    ; print_udec rbx  expands to:
    push STDOUT           ; 1
    push rbx              ; VALUE
    pop rsi
    pop rdi
    call nk_fput_udec     ; nk_fput_udec(fd, value)
```
[[nk_fput_udec]] converts the number with `nk_utoa` and makes one `write` call. It uses only system calls, so it works in `_start` programs and in libc `main` programs alike.

## See also
- [[eprint_udec]]: same, to stderr
- [[print_sdec]]: signed decimal
- [[print_hex]]: hexadecimal
- [[parse_udec]]: the reverse, text to number
- [[print_nl]]
- [[io.inc]], [[libnasmkit Routines]]
