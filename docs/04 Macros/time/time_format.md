---
tags: [macro, layer/time]
layer: "[[time.inc]]"
---
# time_format

Write a Unix time as `YYYY-MM-DD HH:MM:SS` (UTC) into a buffer.

## Syntax
```nasm
time_format BUF, SIZE, SECONDS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | where to write the text | label, register |
| `SIZE` | size of `BUF` in bytes (20 is enough) | register, immediate |
| `SECONDS` | seconds since 1970-01-01 00:00:00 UTC, as from [[time_now]]; negative for earlier times | register, immediate, `qword [mem]` |

## Result
- `BUF` holds the NUL-terminated text; `rax` = its length (19 for years 1970–9999).
- Like [[sprint]]: if `SIZE` is too small the text is cut and `rax` is still the full length.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; fixed.asm - time_format and time_split on known moments
%include "time.inc"
%include "fmt.inc"

section .bss
buf:    resb 32
tm:     resb Tm_size

section .text
global _start
_start:
    time_format buf, 32, 0
    print "%s\n", buf
    time_format buf, 32, 951782400          ; leap day 2000
    print "%s\n", buf
    time_split 951782400, tm
    print "%d-%d-%d weekday %d yearday %d\n", qword [tm + Tm.year], qword [tm + Tm.month], qword [tm + Tm.day], qword [tm + Tm.weekday], qword [tm + Tm.yearday]
    sys_exit 0
```
```text
1970-01-01 00:00:00
2000-02-29 00:00:00
2000-2-29 weekday 2 yearday 59
```

## Notes
- **UTC only.** Local time needs the time-zone database (`/etc/localtime` and the rules in it), which nasmkit does not read. For a local display, add a fixed offset in seconds yourself, or use C's `localtime` in a libc program.
- Negative `SECONDS` give dates before 1970: `-1` is `1969-12-31 23:59:59`.
- The test suite compares this with Python's `datetime` on 300 random dates from year 1 to 9999 on every run, leap years and dates before 1970 included.
- For other layouts get the fields with [[time_split]] and use [[sprint]] with your own format.

## Under the hood
[[time_split]] then [[sprint]] with `"%04d-%02d-%02d %02d:%02d:%02d"`.

## See also
- [[time_split]], [[time_now]], [[sprint]]
