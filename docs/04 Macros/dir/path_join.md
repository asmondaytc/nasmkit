---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# path_join

Put two paths together with one slash between them, without ever writing more than `SIZE` bytes: `rax` = the length of the whole result.

## Syntax
```nasm
path_join DST, A, B, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DST` | address of the buffer for the result | label, register, `qword [mem]` |
| `A` | address of the first part (a directory) | label, register, `qword [mem]`, `"literal"` |
| `B` | address of the second part (a name or relative path) | label, register, `qword [mem]`, `"literal"` |
| `SIZE` | size of `DST` in bytes (often `PATH_MAX`) | register, immediate, `qword [mem]` |

## Result
- `DST` = `A`, a `/`, then `B`, NUL-terminated. No `/` is added if `A` is empty or already ends in `/`; when `A` is not empty, slashes at the start of `B` are dropped (`"src" + "/main.asm"` is `src/main.asm`; `"" + "/etc"` stays `/etc`).
- `rax` = the length of the whole joined path. **`rax >= SIZE` means it did not fit** and `DST` holds only its first `SIZE - 1` bytes (still NUL-terminated), as with [[str_copy]] and [[str_cat]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; path_join.asm - put paths together with exactly one slash
%include "dir.inc"
%include "fmt.inc"

section .bss
buf: resb PATH_MAX

section .text
global _start

proc show, first, second, size
    path_join buf, qword [first], qword [second], qword [size]
    mov rcx, [size]
    .if rax u>= rcx
        print "%-9s + %-9s -> %s  (cut: it is %d bytes long)\n", qword [first], qword [second], buf, rax
    .else
        print "%-9s + %-9s -> %s\n", qword [first], qword [second], buf
    .endif
endproc

_start:
    invoke show, "/usr", "bin", PATH_MAX
    invoke show, "src/", "main.asm", PATH_MAX
    invoke show, "src", "/main.asm", PATH_MAX
    invoke show, "/", "etc", PATH_MAX
    invoke show, "", "notes", PATH_MAX
    invoke show, "/home/me", "notes.txt", 10
    sys_exit 0
```
```text
/usr      + bin       -> /usr/bin
src/      + main.asm  -> src/main.asm
src       + /main.asm -> src/main.asm
/         + etc       -> /etc
          + notes     -> notes
/home/me  + notes.txt -> /home/me/  (cut: it is 18 bytes long)
```

## Notes
- **Check `rax u>= SIZE`** whenever a path comes from outside: a cut path names a different file.
- `DST` must not overlap `A` or `B`.
- This is text work only: nothing is looked up, `..` and `.` stay as they are, and `B` is appended even if it starts with `/` (unlike Python's `os.path.join`, which then throws `A` away).
- With `SIZE` = 0 nothing is written at all.

## Under the hood
```nasm
    push DST
    push A
    push B
    push SIZE
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    call nk_path_join
```
[[nk_path_join]] copies byte by byte, counting every byte but storing only those that fit.

## See also
- [[path_base]], [[path_dir]], [[path_ext]]
- [[str_copy]], [[str_cat]], [[sprint]] (`"%s/%s"` when you know there is no trailing slash)
- [[dir.inc]]
