---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_unlinkat

Remove a file, or with `AT_REMOVEDIR` an empty directory, relative to a directory descriptor. One call that does the job of [[sys_unlink]] and [[sys_rmdir]].

**Syscall:** number 263 (`SYS_unlinkat`) · `man 2 unlinkat` · `int unlinkat(int dirfd, const char *pathname, int flags);`

## Syntax
```nasm
sys_unlinkat DIRFD, PATH [, FLAGS]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DIRFD` | a directory descriptor, or `AT_FDCWD` (-100) | register, immediate |
| `PATH` | what to remove; relative to `DIRFD` unless absolute | label, register, `"string"` |
| `FLAGS` | 0 (default): remove a file; `AT_REMOVEDIR` (0x200): remove an empty directory | immediate |

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-ENOENT` (2), `-EISDIR` (21, a directory without `AT_REMOVEDIR`), `-ENOTDIR` (20, a file with `AT_REMOVEDIR`), `-ENOTEMPTY` (39), `-EACCES` (13), `-EBUSY` (16). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Empty and remove a directory through a descriptor:

```nasm
%include "io.inc"

cstr dir, "/tmp/nk_unlinkat_demo"

section .text
global _start
_start:
    sys_mkdir dir, 0700o
    sys_open dir, O_RDONLY | O_DIRECTORY
    or_die "open dir"
    mov rbx, rax
    sys_openat rbx, "file", O_WRONLY | O_CREAT, 0600o
    sys_close rax
    sys_mkdirat rbx, "sub", 0700o
    sys_unlinkat rbx, "file"        ; flags default to 0: a file
    mov r15, rax
    print_lit "file: "
    print_sdec r15
    print_nl
    sys_unlinkat rbx, "sub"         ; a directory needs AT_REMOVEDIR
    mov r15, rax
    print_lit "sub without AT_REMOVEDIR: "
    print_sdec r15
    print_lit "  (-EISDIR)", 10
    sys_unlinkat rbx, "sub", AT_REMOVEDIR
    mov r15, rax
    print_lit "sub with AT_REMOVEDIR: "
    print_sdec r15
    print_nl
    sys_close rbx
    sys_unlinkat AT_FDCWD, dir, AT_REMOVEDIR    ; absolute path: dirfd unused
    mov r15, rax
    print_lit "the directory itself: "
    print_sdec r15
    print_nl
    sys_exit 0
```
```text
file: 0
sub without AT_REMOVEDIR: -21  (-EISDIR)
sub with AT_REMOVEDIR: 0
the directory itself: 0
```

## Notes
- **`AT_REMOVEDIR` decides what may be removed**; the wrong choice gives `-EISDIR` or `-ENOTDIR` and removes nothing.
- `sys_unlinkat AT_FDCWD, PATH` is [[sys_unlink]]; `sys_unlinkat AT_FDCWD, PATH, AT_REMOVEDIR` is [[sys_rmdir]].
- A removed file that is still open stays readable through its descriptors until the last one is closed; only the name is gone.
- To remove a tree, list it with [[sys_getdents64]], remove the files, recurse into subdirectories, then remove the directory.

## Under the hood
```nasm
    ; sys_unlinkat rbx, "sub", AT_REMOVEDIR  expands to:
    sys SYS_unlinkat, rbx, "sub", 512
```

## See also
- [[sys_unlink]], [[sys_rmdir]]
- [[sys_mkdirat]], [[sys_openat]], [[sys_getdents64]]
- [[File and IO Constants]]
