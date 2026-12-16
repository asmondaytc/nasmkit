---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# ip_format

Write an IPv4 address as text (`"10.20.30.40"`) into a buffer: the opposite of [[ip_parse]].

## Syntax
```nasm
ip_format ADDRESS, BUF
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ADDRESS` | the address, network byte order (low 32 bits are used) | immediate, register, `qword [mem]`, constant such as `INADDR_LOOPBACK` |
| `BUF` | where the text goes: 16 bytes are always enough (`255.255.255.255` + NUL) | label, register, `qword [mem]` |

## Result
- `BUF` holds the dotted text and a NUL.
- `rax` = its length without the NUL (7 to 15).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ip_format.asm - addresses back to text
%include "net.inc"
%include "fmt.inc"

section .bss
text: resb 16                           ; "255.255.255.255" + NUL fits

section .text
global _start
_start:
    ip_format INADDR_LOOPBACK, text     ; rax = length
    print "%s (%d characters)\n", text, rax
    ip_parse "10.20.30.40"
    mov rbx, rax
    ip_format rbx, text
    print "0x%08x is %s\n", rbx, text
    sys_exit 0
```
```text
127.0.0.1 (9 characters)
0x281e140a is 10.20.30.40
```

## Notes
- The address is what [[ip_parse]], [[resolve]] and [[tcp_accept]] (in `rdx`) return, so `tcp_accept fd` followed by `ip_format rdx, buf` shows who connected.
- Never fails and never writes more than 16 bytes.

## Under the hood
[[nk_ip_format]] takes the four bytes from the lowest up and writes each as 1–3 decimal digits.

## See also
- [[ip_parse]], [[tcp_accept]]
- [[net.inc]]
