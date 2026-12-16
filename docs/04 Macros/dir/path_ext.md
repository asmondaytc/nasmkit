---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# path_ext

The extension of the last part of a path: `rax` = a pointer to its `.` (`.gz` in `backup.tar.gz`), or to the terminating NUL if there is none (like Python's `os.path.splitext`).

## Syntax
```nasm
path_ext S
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | address of the path or file name | label, register, `qword [mem]`, `"literal"` |

## Result
- `rax` = address of the last `.` in the last part of `S`; or the address of the NUL at the end of `S` (an empty string) if that part has no `.`, or only dots at its start (`.bashrc` has no extension).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; path_ext.asm - the extension of a file name
%include "dir.inc"
%include "fmt.inc"

cstr source, "lib/dir.asm"

section .bss
buf: resb PATH_MAX

section .text
global _start

proc show, path
    path_ext qword [path]
    print "%-20s -> [%s]\n", qword [path], rax
endproc

_start:
    invoke show, "main.asm"
    invoke show, "backup.tar.gz"
    invoke show, "/home/me/.bashrc"
    invoke show, "v1.2/README"
    invoke show, "Makefile"
    ; a new extension: copy up to the old one, then add the new one
    path_ext source
    lea rcx, [source]
    sub rax, rcx                        ; bytes before the extension
    inc rax                             ; + the NUL
    str_copy buf, source, rax
    str_cat buf, ".o", PATH_MAX
    print "%s -> %s\n", source, buf
    sys_exit 0
```
```text
main.asm             -> [.asm]
backup.tar.gz        -> [.gz]
/home/me/.bashrc     -> []
v1.2/README          -> []
Makefile             -> []
lib/dir.asm -> lib/dir.o
```

## Notes
- The result is never 0, so it can go straight to [[str_eq]] or [[print]]: `path_ext rbx` then `str_eq rax, ".asm"`.
- `rax - S` is the length of everything before the extension (the example uses it to swap the extension).
- Case is kept: compare with [[str_lower]] on a copy if `.ASM` should count as `.asm`. For several extensions, [[glob_match]] with `*.asm` may read better.

## Under the hood
```nasm
    push S
    pop rdi
    call nk_path_ext
```
[[nk_path_ext]] starts from `nk_path_base` and remembers the last `.` and whether anything but dots came before it.

## See also
- [[path_base]], [[path_dir]], [[glob_match]]
- [[dir.inc]]
