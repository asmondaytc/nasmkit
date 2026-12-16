---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_eq

Compare two NUL-terminated strings for equality: `rax` = 1 if they are byte-for-byte the same, 0 if not.

## Syntax
```nasm
str_eq A, B
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `A`, `B` | addresses of the two strings | label, register, `qword [mem]` holding a pointer |

## Result
- `rax` = 1 if equal, 0 if not. The flags are not meaningful: test `rax`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_eq.asm - compare a command-line argument with known words
%include "str.inc"
%include "fmt.inc"

cstr cmd_help, "help"
cstr cmd_quit, "quit"

section .text
global _start
_start:
    cmp qword [rsp], 2          ; argc
    jb .none
    mov rbx, [rsp + 16]         ; argv[1]
    str_eq rbx, cmd_help
    test rax, rax
    jnz .help
    str_eq rbx, cmd_quit
    test rax, rax
    jnz .quit
    print "unknown command: %s\n", rbx
    sys_exit 1
.help:
    print "commands: help, quit\n"
    sys_exit 0
.quit:
    print "bye\n"
    sys_exit 0
.none:
    print "usage: str_eq COMMAND\n"
    sys_exit 2
```
Run as `./build/str_eq help` and `./build/str_eq frob`:
```text
commands: help, quit
unknown command: frob
exit status 1
```

## Notes
- The comparison is exact and case-sensitive. For case-insensitive comparison, lower-case copies first ([[str_lower]]).
- Pass addresses. A string literal (`str_eq rbx, "help"`) is **not** turned into a string: the macro would push the bytes as a number and the call would crash. Define the text with [[cstr]].
- [[str_cmp]] gives the ordering as well.

## Under the hood
Calls [[nk_str_eq]], which calls [[nk_str_cmp]] and turns "difference is 0" into 1.

## See also
- [[str_cmp]], [[str_starts]], [[str_ends]], [[mem_eq]]
- [[str.inc]]
