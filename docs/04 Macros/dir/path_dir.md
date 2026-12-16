---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# path_dir

Everything before the last part of a path, the directory: copied into `DST`, `rax` = its length (like Python's `os.path.dirname`).

## Syntax
```nasm
path_dir DST, S, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DST` | address of the buffer for the result | label, register, `qword [mem]` |
| `S` | address of the path | label, register, `qword [mem]`, `"literal"` |
| `SIZE` | size of `DST` in bytes | register, immediate, `qword [mem]` |

## Result
- `DST` = `S` up to its last `/`, with the slashes at its end removed (unless it is only slashes: `/etc` gives `/`). A path without `/` gives the empty string (not `.`). A path ending in `/` gives that path without the slash (`src/lib/` gives `src/lib`).
- `rax` = the length of the whole result; `rax >= SIZE` means it was cut to `SIZE - 1` bytes, as with [[str_copy]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; path_dir.asm - everything but the last part of a path
%include "dir.inc"
%include "fmt.inc"

section .bss
buf: resb PATH_MAX

section .text
global _start

proc show, path
    path_dir buf, qword [path], PATH_MAX
    print "%-22s -> [%s]\n", qword [path], buf
endproc

_start:
    invoke show, "/usr/include/stdio.h"
    invoke show, "src//main.asm"
    invoke show, "/etc"
    invoke show, "notes.txt"
    invoke show, "src/lib/"
    sys_exit 0
```
```text
/usr/include/stdio.h   -> [/usr/include]
src//main.asm          -> [src]
/etc                   -> [/]
notes.txt              -> []
src/lib/               -> [src/lib]
```

## Notes
- `path_dir` and [[path_base]] split a path into two parts that [[path_join]] puts back together (`src//main.asm` comes back as `src/main.asm`).
- An empty result means "the current directory": use `"."` when you need a path to open.
- `DST` may be the same buffer as `S` (the bytes move forward only).

## Under the hood
```nasm
    push DST
    push S
    push SIZE
    pop rdx
    pop rsi
    pop rdi
    call nk_path_dir
```
[[nk_path_dir]] finds the last `/` with `nk_path_base`, steps back over the slashes before it and copies what is left.

## See also
- [[path_base]], [[path_join]], [[path_ext]]
- [[dir.inc]]
