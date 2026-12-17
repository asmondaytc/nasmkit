---
tags: [macro, layer/ini]
layer: "[[ini.inc]]"
---
# ini_parse

Parse INI-style text that is already in memory (built in, received over a socket, assembled with [[buf.inc]]).

## Syntax
```nasm
ini_parse BUF, LEN
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | address of the text (need not be NUL-terminated) | label, register, `qword [mem]` |
| `LEN` | its length in bytes | immediate, register, `qword [mem]` |

## Result
- `rax` = the handle, or `-EINVAL` with `rdx` = the line number of the first bad line.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0, xmm1 (the searches it uses), flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; ini_parse.asm - built-in defaults as INI text
%include "ini.inc"
%include "fmt.inc"

section .rodata
defaults: db "width = 80", 13, 10            ; CRLF line ends are fine
          db "height=24", 13, 10
          db "[colors]", 13, 10
          db "  background =  black  ", 13, 10
          db "text = white"                  ; no newline at the end
defaults_len equ $ - defaults

section .text
global _start
_start:
    ini_parse defaults, defaults_len
    or_die "defaults"
    mov rbx, rax
    ini_get_num rbx, "", "width", 0
    mov r12, rax
    ini_get_num rbx, "", "height", 0
    print "%d x %d\n", r12, rax
    ini_get rbx, "colors", "background"
    print "background = [%s]\n", rax
    ini_free rbx
    sys_exit 0
```
```text
$ ./build/ini_parse
80 x 24
background = [black]
```

## Notes
- The text is copied: `BUF` can be changed or freed as soon as `ini_parse` returns.
- A UTF-8 byte order mark at the start is skipped; CR before LF is removed with the other surrounding whitespace.

## Under the hood
[[nk_ini_parse]] copies the text once and cuts the names and values out of the copy in place (a NUL after each). Sections are a [[map.inc|Map]] from name to a Map of keys; the keys point into a [[vec.inc|Vec]] of entries in file order.

## See also
- [[ini_load]], [[ini_get]], [[ini.inc]]
