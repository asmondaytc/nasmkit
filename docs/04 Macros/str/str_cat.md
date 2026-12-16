---
tags: [macro, layer/str]
layer: "[[str.inc]]"
---
# str_cat

Append a NUL-terminated string to the string already in a buffer, never writing past the buffer's size (BSD `strlcat`).

## Syntax
```nasm
str_cat DST, SRC, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DST` | address of a buffer holding a NUL-terminated string (writable) | label, register |
| `SRC` | address of the string to append | label, register, `qword [mem]` |
| `SIZE` | size of the whole `DST` buffer in bytes (not the space left) | register, immediate, `qword [mem]` |

## Result
- As much of `SRC` as fits is appended, and the result is zero-terminated.
- `rax` = the length the complete result would have: `strlen(DST before) + strlen(SRC)`. If `rax >= SIZE`, it was cut.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; str_cat.asm - build a path piece by piece in a fixed buffer
%include "str.inc"
%include "fmt.inc"

cstr dir,  "/home/you"
cstr sep,  "/"
cstr file, "notes.txt"

section .bss
path:   resb 24

section .text
global _start
_start:
    str_copy path, dir, 24
    str_cat path, sep, 24
    str_cat path, file, 24
    mov rbx, rax
    print "%s (%d bytes)\n", path, rbx
    str_cat path, file, 24      ; 19 + 9 = 28 does not fit in 24
    mov rbx, rax
    print "%s (wanted %d bytes)\n", path, rbx
    sys_exit 0
```
```text
/home/you/notes.txt (19 bytes)
/home/you/notes.txtnote (wanted 28 bytes)
```

## Notes
- `SIZE` is the size of the buffer, the same number for every call on it; you do not subtract what is already used.
- `DST` must already hold a terminated string: start with [[str_copy]] or a zero byte (`mov byte [buf], 0`).
- If no zero is found in the first `SIZE` bytes of `DST`, nothing is written and `rax` = `SIZE + strlen(SRC)`.
- For text with numbers in it, one [[sprint]] is usually simpler than several `str_cat`s.

## Under the hood
[[nk_str_cat]] finds the end of `DST` (looking at most `SIZE` bytes), then calls [[nk_str_copy]] with the space left.

## See also
- [[str_copy]], [[sprint]]
- [[str.inc]]
