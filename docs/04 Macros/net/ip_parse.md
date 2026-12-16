---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# ip_parse

Turn the text of an IPv4 address such as `"192.168.1.20"` into the 32-bit value a `sockaddr_in` wants: `rax` = the address in network byte order, or `-EINVAL`.

## Syntax
```nasm
ip_parse STRING
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STRING` | address of a NUL-terminated string | a string literal, label, register, `qword [mem]` |

## Result
- `rax` = the address as a dword in **network byte order**, exactly as it sits in memory in a `sockaddr_in`: `127.0.0.1` gives `0x0100007F` (= `INADDR_LOOPBACK`), the first number in the lowest byte. The upper 32 bits are 0.
- `rax` = `-EINVAL` (-22) if the string is not exactly four decimal numbers 0–255 separated by dots. Test with [[jerr]] or `test rax, rax` / `js`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ip_parse.asm - check some address strings
%include "net.inc"
%include "fmt.inc"

section .data
tests:  dq .a, .b, .c, .d, .e, 0
.a: db "192.168.1.20", 0
.b: db "127.0.0.1", 0
.c: db "256.1.1.1", 0
.d: db "10.0.0", 0
.e: db "010.0.0.1", 0

section .text
global _start
_start:
    lea rbx, [tests]
.next:
    mov r12, [rbx]
    test r12, r12
    jz .done
    ip_parse r12                        ; rax = address or -EINVAL
    jerr .bad
    print "%-12s -> 0x%08x\n", r12, rax
    jmp .step
.bad:
    print "%-12s -> not an IPv4 address\n", r12
.step:
    add rbx, 8
    jmp .next
.done:
    sys_exit 0
```
```text
192.168.1.20 -> 0x1401a8c0
127.0.0.1    -> 0x0100007f
256.1.1.1    -> not an IPv4 address
10.0.0       -> not an IPv4 address
010.0.0.1    -> not an IPv4 address
```

## Notes
- Strict, like Python's `ipaddress`: no spaces, no empty parts, no fifth part, no trailing dot, and **no leading zeros** (`010.0.0.1` is refused, because the C library's `inet_aton` reads `010` as octal 8). `make test` compares it with Python on 3000 random strings.
- Shorthand forms that `inet_aton` accepts (`127.1`, `0x7f.0.0.1`, a single 32-bit number) are refused.
- Names (`localhost`) are not addresses: use [[resolve]], which calls `ip_parse` first.
- Network order is also what [[ip_format]], [[tcp_listen]] and [[tcp_accept]] use, so values pass between them unchanged.

## Under the hood
[[nk_ip_parse]] reads up to three digits per part, refuses a digit after a leading 0, checks the range, and shifts each part into place (part 1 into bits 0–7, part 4 into bits 24–31). No system calls.

## See also
- [[ip_format]], [[resolve]]
- [[Socket Constants]] (`INADDR_ANY`, `INADDR_LOOPBACK`, `struct sockaddr_in`)
- [[net.inc]]
