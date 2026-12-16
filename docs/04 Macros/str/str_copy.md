---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_copy

Copy a NUL-terminated string into a buffer of known size, never writing past it and always ending it with a zero (BSD `strlcpy`).

## Syntax
```nasm
str_copy DST, SRC, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DST` | address of the destination buffer (writable) | label, register |
| `SRC` | address of the source string | label, register, `qword [mem]` |
| `SIZE` | size of `DST` in bytes, including the zero | register, immediate, `qword [mem]` |

## Result
- `DST` holds the first `SIZE - 1` bytes of `SRC` at most, followed by a zero. With `SIZE` = 0 nothing is written.
- `rax` = the full length of `SRC`. If `rax >= SIZE`, the copy was cut short.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_copy.asm - bounded copy; rax says whether it fitted
%include "str.inc"
%include "fmt.inc"

cstr short_text, "fits"
cstr long_text,  "this is too long for the buffer"

section .bss
buf:    resb 10

section .text
global _start
_start:
    str_copy buf, short_text, 10
    mov rbx, rax
    print "[%s] source length %d\n", buf, rbx
    str_copy buf, long_text, 10
    mov rbx, rax
    print "[%s] source length %d", buf, rbx
    cmp rbx, 10
    jb .ok
    print " -> cut to 9 bytes + NUL\n"
    sys_exit 0
.ok:
    print "\n"
    sys_exit 0
```
```text
[fits] source length 4
[this is t] source length 31 -> cut to 9 bytes + NUL
```

## Notes
- Unlike C's `strcpy` it cannot overflow `DST`; unlike `strncpy` the result is always terminated and the rest of the buffer is not zero-filled.
- `DST` must be writable: a [[cstr]] string lives in read-only `.rodata`, and copying into it crashes with `SIGSEGV` (see [[str_upper]]).
- The copy is also the usual way to get a **changeable** copy of read-only text before [[str_upper]], [[str_lower]] or cutting it with a zero byte.
- `SRC` and `DST` must not overlap; use [[mem_copy]] for overlapping memory.
- Copying a piece given as pointer + length (from [[next_token]] or [[str_trim]]): pass `length + 1` as `SIZE` and the piece is copied and terminated (see the [[str.inc]] example). This is safe because the piece lies inside a NUL-terminated string; `rax` is then the length of the rest of that string, not of the piece.
- **Not** for lines from [[read_line]]: they are not NUL-terminated, and `str_copy` measures its whole source with `strlen` for the result, which reads past the line. Copy those with [[mem_copy]] and store the `0` yourself: `mem_copy buf, rax, rdx` then `mov byte [buf + len], 0` (see [[Recipe - Count Words with a Map]]).

## Under the hood
[[nk_str_copy]] copies byte by byte, writes the zero, then measures `SRC` with [[nk_strlen]] for the return value.

## See also
- [[str_cat]], [[sprint]], [[mem_copy]]
- [[Strings - Length vs NUL-terminated]], [[str.inc]]
