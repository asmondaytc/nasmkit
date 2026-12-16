---
tags: [macro, layer/fmt]
layer: "[[fmt.inc]]"
---
# fmt_size

Write a size in bytes as text for people: `1023 B`, `4.5 KiB`, `293.0 KiB`, `1.2 GiB`. For file sizes, memory use, download totals, "freed 12.4 MiB".

## Syntax
```nasm
fmt_size BUF, BYTES
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | where the text goes: at least `FMT_SIZE_MAX` (16) bytes | label, register, `qword [mem]` |
| `BYTES` | the size, 0 to 2⁶⁴−1 (unsigned) | register, immediate, `qword [mem]` |

## Result
- `BUF` holds the text and a terminating NUL (11 bytes at most).
- `rax` = the length of the text, without the NUL (3 to 10).

The text, exactly:
- **Below 1024 bytes:** the number and `B`: `0 B`, `1 B`, `1023 B`.
- **From 1024 bytes:** the size in the largest unit that is not larger than it, with **one decimal**, and the unit: `KiB` (1024), `MiB` (1024²), `GiB`, `TiB`, `PiB`, `EiB` (1024⁶). The decimal is rounded to the nearest (a half rounds up): 4607 bytes is 4.499 KiB, `4.5 KiB`; 1075 bytes is 1.0498 KiB, `1.0 KiB`.
- **Rounding up to the next unit:** a size that would round to 1024.0 of its unit is written as 1.0 of the next one: 1048575 bytes (1 MiB − 1) is `1.0 MiB`, not `1024.0 KiB`.
- The largest value, 2⁶⁴−1, is `16.0 EiB`.

So the longest texts are `1023.9 KiB` and the like (10 characters).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; fmt_size.asm - file sizes the way people read them
%include "fmt.inc"

section .data
sizes:  dq 0, 1023, 1024, 4608, 300000, 1048575, 1288490189, 5000000000000, -1
nsizes  equ ($ - sizes) / 8

section .bss
text:   resb FMT_SIZE_MAX

section .text
global _start
_start:
    xor ebx, ebx
.next:
    mov r12, [sizes + rbx*8]
    fmt_size text, r12
    print "%20u bytes = %-10s (%d characters)\n", r12, text, rax
    inc rbx
    cmp rbx, nsizes
    jb .next
    sys_exit 0
```
```text
$ ./build/fmt_size
                   0 bytes = 0 B        (3 characters)
                1023 bytes = 1023 B     (6 characters)
                1024 bytes = 1.0 KiB    (7 characters)
                4608 bytes = 4.5 KiB    (7 characters)
              300000 bytes = 293.0 KiB  (9 characters)
             1048575 bytes = 1.0 MiB    (7 characters)
          1288490189 bytes = 1.2 GiB    (7 characters)
       5000000000000 bytes = 4.5 TiB    (7 characters)
18446744073709551615 bytes = 16.0 EiB   (8 characters)
```

## Notes
- **Binary units, always one decimal.** KiB is 1024 bytes (what `ls -lh`, `du -h` and `free -h` mean by K). `du -h` and `ls -lh` differ in two ways: they round **up** (a byte over 4.0K is `4.1K`) and drop the decimal from 10 on (`12K`); `fmt_size` rounds to the nearest and always shows one decimal (`12.0 KiB`), so sizes in a column line up on the decimal point. The reports of `apps/dupes` use it.
- **One decimal is a rounded value.** Do not parse the text back or add sizes up as text: keep the byte counts and format the total.
- `BUF` must have room for 11 bytes; `FMT_SIZE_MAX` (16) is the size to reserve. A smaller buffer is overwritten past its end.
- For a [[buf.inc|growable buffer]] use [[buf_size]]; inside a longer line, `fmt_size` first and then [[print]] with `%s`, as in the example.
- Safe from several threads ([[thread.inc]]): everything is on the stack and in `BUF`.

## Under the hood
```nasm
    ; fmt_size text, r12  expands to:
    __nk_load_c text, r12        ; rdi = BUF, rsi = BYTES
    call nk_fmt_size
```
[[nk_fmt_size]] (`lib/fmtsize.asm`) finds the unit with shifts, computes the tenths as `(BYTES × 10 + unit / 2) / unit` with a 128-bit product (so 2⁶⁴−1 works), and writes the digits with [[nk_utoa]]. `make test` compares it with a Python version on 10,000 sizes: every size up to 3000, both sides of every unit, every rounding step near each unit's start and end, the largest 64-bit values and random sizes.

## See also
- [[buf_size]]: the same, appended to a growable buffer
- [[sprint]], [[print]]: for the rest of the line
- [[fmt.inc]]
