---
tags: [macro, layer/fmt]
layer: "[[fmt.inc]]"
---
# sprint

Format text like [[print]], but into a buffer in memory, always ending it with a zero byte and never writing past its size (C's `snprintf`).

## Syntax
```nasm
sprint BUF, SIZE, FMT [, ARG1 ... ARG10]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | address of the destination buffer | label, register |
| `SIZE` | size of the buffer in bytes, including room for the terminating zero | register, immediate, `qword [mem]` |
| `FMT` | the format; everything [[print]] accepts | string literal, or label/register of a NUL-terminated string |
| `ARG1`… | one 64-bit value per conversion (`%S` takes two) | register, immediate, label, `qword [mem]` |

## Result
- `BUF` holds the text and a terminating zero. At most `SIZE - 1` text bytes are stored; anything longer is cut off.
- `rax` = the length of the **whole** text, as if the buffer had been big enough (not counting the zero). So:
  - `rax < SIZE`: everything fitted, and `rax` is the string's length.
  - `rax >= SIZE`: the text was cut; a buffer of `rax + 1` bytes would have been needed.
- With `SIZE` = 0 nothing is written, not even the zero; `rax` is still the full length (handy to measure first).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm7, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, xmm8–xmm15

## Example
```nasm
; sprint_ex.asm - sprint formats into memory; rax = full length
%include "fmt.inc"

section .bss
buf:    resb 64
small:  resb 8

section .text
global _start
_start:
    sprint buf, 64, "user-%04d.log", 7
    mov rbx, rax
    print "[%s] length %d\n", buf, rbx

    sprint small, 8, "%s", longtext     ; does not fit in 8 bytes
    mov rbx, rax
    print "[%s] full length %d", small, rbx
    cmp rbx, 8
    jb .fits
    print " -> cut (rax >= size)\n"
    jmp .done
.fits:
    print "\n"
.done:
    sys_exit 0

section .rodata
longtext: db "a longer sentence", 0
```
```text
[user-0007.log] length 13
[a longe] full length 17 -> cut (rax >= size)
```

## Notes
- `sprint` makes no system calls: it is pure computation, usable anywhere.
- The result is a normal C string: pass it to [[print_cstr]], `%s`, [[sys_open]] (as a file name), GTK, ncurses…
- `BUF` must be writable memory (`.bss`, `.data`, the stack, or [[alloc_pages]]), not a [[cstr]] string, which is read-only.
- To turn a number into text, `sprint buf, 32, "%d", rax` is the general way; [[print_udec]] and friends only print.

## Under the hood
The arguments are pushed as for [[print]], then `rdi` = `BUF`, `rsi` = `SIZE`, `rdx` = the format, `rcx` = the argument array, `r8` = the argument count, and [[nk_vsprint]] is called. It formats straight into `BUF` and counts the bytes that did not fit.

## See also
- [[print]]: conversions and flags
- [[str_copy]], [[str_cat]]: bounded copying
- [[fmt.inc]], [[str.inc]]
