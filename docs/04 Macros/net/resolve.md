---
tags: [macro, layer/net]
layer: "[[net.inc]]"
---
# resolve

Look up a host name and get its IPv4 address: `rax` = address (network byte order) or `-errno`. Numeric addresses, `/etc/hosts` and DNS, with no C library.

## Syntax
```nasm
resolve NAME
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | a host name (`"example.com"`, `"localhost"`) or a numeric address (`"10.0.0.1"`), NUL-terminated | a string literal, label, register, `qword [mem]` |

## Result
- `rax` = the IPv4 address in network byte order (pass it to [[ip_format]], or let [[tcp_connect]] call `resolve` for you).
- `rax` < 0 on failure:

| Value | Meaning |
|---|---|
| `-ENOENT` (-2) | no such name: not in the hosts file, and the DNS server answered NXDOMAIN or had no A record |
| `-ETIMEDOUT` (-110) | the DNS server did not answer (every attempt timed out) |
| `-ECONNREFUSED` (-111) | nothing listens on the nameserver's port |
| `-EIO` (-5) | the server reported a failure (SERVFAIL, REFUSED) or sent a broken reply |
| `-EINVAL` (-22) | not a valid name: empty, longer than 253 characters, an empty or 64+ character label (`a..b`) |

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; resolve.asm - look up host names
;   resolve [NAME...]       default: localhost
%include "net.inc"
%include "fmt.inc"
%include "args.inc"

section .bss
text: resb 16

section .text
global _start
_start:
    args_init                           ; also lets resolve see $NK_HOSTS
    mov r12, 1                          ; argument index
.next:
    arg r12
    test rax, rax
    jnz .have
    cmp r12, 1
    jne .done
    lea rax, [localhost]                ; no arguments: look up localhost
.have:
    mov rbx, rax
    resolve rbx                         ; rax = address or -errno
    jerr .failed
    ip_format rax, text
    print "%s -> %s\n", rbx, text
    jmp .step
.failed:
    push rax
    eprint "%s: ", rbx
    pop rax
    eprint_errno
    eprint_lit 10
.step:
    inc r12
    jmp .next
.done:
    sys_exit 0

section .rodata
localhost: db "localhost", 0
```
```text
localhost -> 127.0.0.1
```
With another hosts file and more names:
```text
$ printf '10.0.0.7 webserver web\n' > myhosts
$ NK_HOSTS=myhosts build/resolve web 1.2.3.4 a..b
web -> 10.0.0.7
1.2.3.4 -> 1.2.3.4
a..b: Invalid argument
```
An unknown name prints `No such file or directory`, the text of `ENOENT`; a program that shows errors to people should say "unknown host" itself, as [[Example - http_get]] does.

## Notes
- **The order** is that of the C library with `hosts: files dns`:
  1. a numeric address is returned at once ([[ip_parse]]);
  2. the hosts file, `/etc/hosts`: the first line whose address is IPv4 and that lists the name (case does not matter, `#` starts a comment, IPv6 lines are skipped);
  3. one DNS query for an A record, over UDP, to the first IPv4 `nameserver` in `/etc/resolv.conf` (127.0.0.1 if there is none, as in the C library). In the answer, the first A record counts; CNAME records before it (`www.example.com` → `example.com`) are passed over.
- **Timeouts:** each attempt waits 3 seconds, and there are 2 attempts (the query is sent again once). `options timeout:N attempts:N` in `resolv.conf` changes that, as for the C library. A reply with the wrong id (not an answer to this query) is ignored and the wait goes on.
- **Not done:** `search`/`domain` suffixes (a short name like `myhost` is asked as it is), IPv6 (AAAA), TCP fallback for huge replies, DNSSEC, caching, `nsswitch.conf` (mDNS, LDAP ...). On a system with systemd-resolved, `/etc/resolv.conf` points to 127.0.0.53, which works.
- **For tests**, two environment variables replace the files: `NK_HOSTS` (another hosts file) and `NK_RESOLV_CONF` (another resolv.conf). In that file, `nameserver 127.0.0.1:5353` with a port is a nasmkit extension, so a test can run its own DNS server on a high port. Environment variables are only visible after [[args_init]] (or [[args_init_main]]), as in the example.
- Names ending with a dot (`example.com.`) are accepted.

## Under the hood
[[nk_resolve]] tries [[nk_ip_parse]]; then reads the hosts file with [[nk_read_file]] and walks it line by line; then reads `resolv.conf` the same way, builds a DNS query on the stack (12-byte header with a random id from `getrandom`, the name as length-prefixed labels, type A, class IN), sends it on a UDP socket **connected** to the server (so the kernel drops packets from anyone else) and waits with `poll`. The reply's header, question and answer records are checked against its length before anything is read.

## See also
- [[tcp_connect]] (calls `resolve`)
- [[ip_parse]], [[ip_format]]
- [[Example - http_get]]
- [[net.inc]]
