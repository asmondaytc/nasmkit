---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# is_dir

Is there a directory at this path? `rax` = 1 or 0 (the shell's `test -d`).

## Syntax
```nasm
is_dir PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | address of the path | label, register, `qword [mem]`, `"literal"` |

## Result
- `rax` = 1 if `PATH` is a directory or a symbolic link to one; 0 for anything else, including a path that does not exist or cannot be reached.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; is_dir.asm - directory or not
%include "dir.inc"
%include "fmt.inc"

section .text
global _start

proc show, path
    is_dir qword [path]
    print "%-14s %d\n", qword [path], rax
endproc

_start:
    invoke show, "/"
    invoke show, "/proc/self"           ; a link to a directory
    invoke show, "/dev/null"
    invoke show, "/nonexistent"
    sys_exit 0
```
```text
/              1
/proc/self     1
/dev/null      0
/nonexistent   0
```

## Notes
- **Links are followed**, like `test -d`. To tell a link to a directory from the directory itself, use [[file_type]] (it says `DT_LNK`).
- Errors are folded into 0. When the reason matters (missing or forbidden?), use [[file_type]], which returns `-errno`.
- Checking first and then opening leaves a moment in which the directory can change. When you are going to read it anyway, just call [[dir_open]] and look at its error.

## Under the hood
```nasm
    push PATH
    pop rdi
    call nk_is_dir
```
[[nk_is_dir]] calls `newfstatat(AT_FDCWD, PATH, buffer, 0)` and tests `(st_mode & 0xF000) == 0x4000` (`S_IFDIR`).

## See also
- [[file_type]], [[file_size]], [[dir_open]]
- [[dir.inc]]
