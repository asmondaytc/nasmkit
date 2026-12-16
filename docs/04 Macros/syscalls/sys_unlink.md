---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_unlink

Delete a name from the filesystem. When the last name is gone and no process has the file open, the file's space is freed.

**Syscall:** number 87 (`SYS_unlink`) · `man 2 unlink` · `int unlink(const char *pathname);`

## Syntax
```nasm
sys_unlink PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | NUL-terminated path of a file, symbolic link, socket or FIFO | label, register |

## Result
- `rax` = 0 on success.
- `rax` = `-errno` on failure: `-ENOENT` (2, no such name), `-EISDIR` (21, it is a directory: use [[sys_rmdir]]), `-EACCES` (13, the directory is not writable), `-EPERM` (1, sticky directory such as `/tmp` and you are not the owner), `-EROFS` (30), `-EBUSY` (16). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .rodata
file: db "scratch.tmp", 0

section .text
global _start
_start:
    sys_open file, O_WRONLY|O_CREAT|O_TRUNC, 0o600
    or_die "create"
    sys_close rax

    sys_unlink file
    or_die "unlink"
    print_lit "deleted scratch.tmp", 10

    sys_unlink file             ; gone already
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "unlink again: "
    print_sdec r15
    print_lit "  (-ENOENT)", 10
    sys_exit 0
```
```text
deleted scratch.tmp
unlink again: -2  (-ENOENT)
```

## Notes
- **Permission comes from the directory**, not the file: you need write access to the directory that holds the name. A read-only file can still be unlinked.
- **Open files survive.** A process that has the file open can keep reading and writing it after unlink; the data is freed when the last descriptor closes. Creating a file and unlinking it at once is a common way to get a temporary file that disappears on exit.
- Unlinking a symbolic link removes the link, not its target.
- To delete only if it exists, call `sys_unlink` and treat `-ENOENT` as success.

## Under the hood
```nasm
    ; sys_unlink file  expands to:
    sys SYS_unlink, file
```

## See also
- [[sys_rmdir]]: for directories
- [[sys_rename]]
- [[sys_open]]
