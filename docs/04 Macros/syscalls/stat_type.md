---
tags: [macro, layer/syscalls]
layer: "[[syscalls.inc]]"
---
# stat_type

Get the type of a file from the `struct stat` that [[sys_stat]], [[sys_fstat]] or [[sys_fstatat]] filled: `rax` = `DT_REG`, `DT_DIR`, `DT_LNK` …, the same numbers as [[dir_next]] and [[dir_walk]] give.

## Syntax
```nasm
stat_type ST
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ST` | the address of a filled `Stat` (`Stat_size` bytes) | label, register, `qword [mem]` |

## Result
- `rax` = `(st_mode >> 12) & 15`: `DT_FIFO` (1), `DT_CHR` (2), `DT_DIR` (4), `DT_BLK` (6), `DT_REG` (8), `DT_LNK` (10), `DT_SOCK` (12). The `DT_*` names are defined in [[dir.inc]] ([[File and IO Constants#Directory entry types]]).

## Registers
- **Clobbers:** rax, rdi, flags
- **Preserves:** everything else

## Example
```nasm
; stat_type.asm - what kind of file is each argument?
%include "fmt.inc"
%include "args.inc"
%include "dir.inc"                  ; the DT_* names

section .bss
st:     resb Stat_size

section .text
global _start
_start:
    args_init
    mov ebx, 1
.next:
    arg rbx
    test rax, rax
    jz .done
    mov r12, rax
    ; AT_SYMLINK_NOFOLLOW: a symbolic link is reported as one (like lstat)
    sys_fstatat AT_FDCWD, r12, st, AT_SYMLINK_NOFOLLOW
    .if rax != 0
        print "%-12s ?\n", r12
    .else
        stat_type st
        lea rcx, [t_other]
        .if rax == DT_REG
            lea rcx, [t_file]
        .elseif rax == DT_DIR
            lea rcx, [t_dir]
        .elseif rax == DT_LNK
            lea rcx, [t_link]
        .elseif rax == DT_CHR
            lea rcx, [t_chr]
        .endif
        print "%-12s %s (DT_* = %d)\n", r12, rcx, rax
    .endif
    inc rbx
    jmp .next
.done:
    sys_exit 0

section .rodata
t_file:  db "regular file", 0
t_dir:   db "directory", 0
t_link:  db "symbolic link", 0
t_chr:   db "character device", 0
t_other: db "something else", 0
```
```text
$ ln -s report.txt link
$ ./build/stat_type report.txt photos link /dev/null /nope
report.txt   regular file (DT_* = 8)
photos       directory (DT_* = 4)
link         symbolic link (DT_* = 10)
/dev/null    character device (DT_* = 2)
/nope        ?
```

## Notes
- **A symbolic link is only reported as one** if the `stat` did not follow it: use [[sys_fstatat]] with `AT_SYMLINK_NOFOLLOW`, as the example does. [[sys_stat]] follows links and gives the type of the target.
- The same test without the `DT_*` numbers: `mov eax, [st + Stat.st_mode]`, `and eax, S_IFMT`, then compare with `S_IFDIR`, `S_IFREG` … (in `syscalls.inc`, see [[File and IO Constants#struct stat]]).
- For a type alone, without the size or the times, [[file_type]] does the `stat` itself.
- `ST` is an address: for a [[local]] `st:Stat_size`, write `lea rax, [st]` and pass `rax`.

## Under the hood
```nasm
    ; stat_type st  expands to:
    __nk_load_c st               ; rdi = ST
    mov eax, [rdi + Stat.st_mode]
    shr eax, 12
    and eax, 15
```

## See also
- [[sys_stat]], [[sys_fstatat]], [[file_type]]
- [[File and IO Constants#struct stat]], [[syscalls.inc]]
