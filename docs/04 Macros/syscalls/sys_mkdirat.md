---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_mkdirat

Create a directory relative to a directory descriptor, the `*at` form of [[sys_mkdir]].

**Syscall:** number 258 (`SYS_mkdirat`) · `man 2 mkdirat` · `int mkdirat(int dirfd, const char *pathname, mode_t mode);`

## Syntax
```nasm
sys_mkdirat DIRFD, PATH, MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `DIRFD` | a directory opened with `O_DIRECTORY`, or `AT_FDCWD` (-100) for the current directory | register, immediate |
| `PATH` | the new directory; a relative path is taken from `DIRFD`, an absolute one ignores it | label, register, `"string"` |
| `MODE` | permissions, octal (`0755o`), reduced by the umask | immediate, register |

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-EEXIST` (17), `-ENOENT` (2, a parent is missing), `-ENOTDIR` (20, `DIRFD` is not a directory), `-EACCES` (13), `-EBADF` (9). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Create a directory inside `/tmp` through a descriptor for `/tmp`:

```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_open "/tmp", O_RDONLY | O_DIRECTORY
    or_die "open /tmp"
    mov rbx, rax                    ; rbx = a descriptor for /tmp
    sys_mkdirat rbx, "nk_mkdirat_demo", 0755o   ; creates /tmp/nk_mkdirat_demo
    mov r15, rax
    print_lit "mkdirat: "
    print_sdec r15
    print_nl
    sys_mkdirat rbx, "nk_mkdirat_demo", 0755o
    mov r15, rax
    print_lit "again: "
    print_sdec r15
    print_lit "  (-EEXIST)", 10
    sys_unlinkat rbx, "nk_mkdirat_demo", AT_REMOVEDIR
    sys_close rbx
    sys_exit 0
```
```text
mkdirat: 0
again: -17  (-EEXIST)
```

## Notes
- **Why `*at`:** a descriptor keeps referring to the same directory even if it is renamed or the current directory changes, and saves building long paths by string concatenation.
- `sys_mkdirat AT_FDCWD, PATH, MODE` is the same as [[sys_mkdir]].
- Only the last component is created; for `a/b/c` create `a`, then `a/b`, then `a/b/c`.
- Remove the directory again with [[sys_unlinkat]] and `AT_REMOVEDIR`.

## Under the hood
```nasm
    ; sys_mkdirat rbx, "nk_mkdirat_demo", 0755o  expands to:
    sys SYS_mkdirat, rbx, "nk_mkdirat_demo", 493
```

## See also
- [[sys_mkdir]], [[sys_rmdir]]
- [[sys_unlinkat]], [[sys_openat]], [[sys_fstatat]], [[sys_faccessat]]: the other `*at` calls
- [[sys_umask]]
- [[File and IO Constants]]
