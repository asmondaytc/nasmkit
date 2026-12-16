---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_rmdir

Remove a directory. It must be empty.

**Syscall:** number 84 (`SYS_rmdir`) · `man 2 rmdir` · `int rmdir(const char *pathname);`

## Syntax
```nasm
sys_rmdir PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | NUL-terminated path of the directory | label, register |

## Result
- `rax` = 0 on success.
- `rax` = `-errno` on failure: `-ENOTEMPTY` (39, it still has entries), `-ENOENT` (2), `-ENOTDIR` (20, not a directory: use [[sys_unlink]] for files), `-EACCES` (13), `-EBUSY` (16, a mount point), `-EINVAL` (22, the path ends in `.`). See [[Error Handling]]. `ENOTEMPTY` is not defined in `syscalls.inc`.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .rodata
dir:  db "tmpdir", 0
file: db "tmpdir/file", 0

section .text
global _start
_start:
    sys_mkdir dir, 0o755
    or_die "mkdir"
    sys_open file, O_WRONLY|O_CREAT, 0o644
    or_die "create"
    sys_close rax

    sys_rmdir dir
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "rmdir with a file inside: "
    print_sdec r15
    print_lit "  (-ENOTEMPTY)", 10

    sys_unlink file
    or_die "unlink"
    sys_rmdir dir
    or_die "rmdir"
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "rmdir after emptying it: "
    print_sdec r15
    print_nl
    sys_exit 0
```
```text
rmdir with a file inside: -39  (-ENOTEMPTY)
rmdir after emptying it: 0
```

## Notes
- To delete a tree, remove its files with [[sys_unlink]] and its subdirectories with `sys_rmdir`, deepest first. Listing a directory needs `getdents64` (number 217) through [[sys]].
- `unlinkat` (`SYS_unlinkat`, 263) with flag `AT_REMOVEDIR` (0x200) does the same relative to a directory descriptor: `sys SYS_unlinkat, AT_FDCWD, path, 0x200`.

## Under the hood
```nasm
    ; sys_rmdir dir  expands to:
    sys SYS_rmdir, dir
```

## See also
- [[sys_mkdir]]
- [[sys_unlink]]: remove files
- [[sys_rename]]
