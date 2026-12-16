---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_mkdir

Create a new, empty directory.

**Syscall:** number 83 (`SYS_mkdir`) · `man 2 mkdir` · `int mkdir(const char *pathname, mode_t mode);`

## Syntax
```nasm
sys_mkdir PATH, MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | NUL-terminated path of the new directory | label, register |
| `MODE` | permission bits, in octal: `0o755` (rwxr-xr-x) or `0o700` (private) | immediate, register |

## Result
- `rax` = 0 on success.
- `rax` = `-errno` on failure: `-EEXIST` (17, the name exists, as a directory or anything else), `-ENOENT` (2, a parent directory is missing), `-EACCES` (13, parent not writable), `-ENOTDIR` (20), `-ENOSPC` (28), `-EROFS` (30). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .rodata
dir: db "demo_dir", 0

section .text
global _start
_start:
    sys_mkdir dir, 0o755
    or_die "mkdir"
    print_lit "created demo_dir", 10

    sys_mkdir dir, 0o755        ; second time: already exists
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "again: "
    print_sdec r15
    print_lit "  (-EEXIST)", 10

    sys_rmdir dir
    sys_exit 0
```
```text
created demo_dir
again: -17  (-EEXIST)
```

## Notes
- **Directories need the execute bit** (`x`) to be entered or searched. `0o644` creates a directory you cannot use; use `0o755` or `0o700`.
- **The umask applies:** the result is `MODE & ~umask`.
- **It does not create parents.** For `a/b/c`, create `a`, then `a/b`, then `a/b/c`, treating `-EEXIST` as success at each step (like `mkdir -p`).
- Octal: write `0o755`; plain `755` is decimal.

## Under the hood
```nasm
    ; sys_mkdir dir, 0o755  expands to:
    sys SYS_mkdir, dir, 0o755
```

## See also
- [[sys_rmdir]]: remove an empty directory
- [[sys_chdir]], [[sys_stat]]
- [[sys_open]]: create files
