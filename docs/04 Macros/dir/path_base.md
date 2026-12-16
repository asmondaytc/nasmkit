---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# path_base

The last part of a path, the file name: `rax` = a pointer into the string, after its last `/` (like Python's `os.path.basename`).

## Syntax
```nasm
path_base S
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `S` | address of the path | label, register, `qword [mem]`, `"literal"` |

## Result
- `rax` = address of the first byte after the last `/` in `S`, or `S` itself if there is no `/`. If `S` ends in `/`, that is the empty string at its end.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; path_base.asm - the last part of a path
%include "dir.inc"
%include "fmt.inc"

section .text
global _start

proc show, path
    path_base qword [path]
    print "%-22s -> [%s]\n", qword [path], rax
endproc

_start:
    invoke show, "/usr/include/stdio.h"
    invoke show, "notes.txt"
    invoke show, "src/lib/"
    invoke show, "/"
    sys_exit 0
```
```text
/usr/include/stdio.h   -> [stdio.h]
notes.txt              -> [notes.txt]
src/lib/               -> []
/                      -> []
```

## Notes
- Nothing is copied: the result points into `S` and is valid as long as `S` is.
- For "the name of the directory `src/lib/`", remove the trailing slashes first ([[Application - ff|ff]]'s `name_of` does this for its start points).
- No system call, no checks: any string is fine.

## Under the hood
```nasm
    push S
    pop rdi
    call nk_path_base
```
[[nk_path_base]] scans once and remembers the position after each `/`.

## See also
- [[path_dir]], [[path_ext]], [[path_join]]
- [[dir.inc]]
