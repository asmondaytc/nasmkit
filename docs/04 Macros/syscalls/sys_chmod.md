---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_chmod

Change the permission bits of a file or directory.

**Syscall:** number 90 (`SYS_chmod`) · `man 2 chmod` · `int chmod(const char *pathname, mode_t mode);`

## Syntax
```nasm
sys_chmod PATH, MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | the file; a symbolic link is followed | label, register, `"string"` |
| `MODE` | new permissions, octal: `0755o`, `0644o` | immediate, register |

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-EPERM` (1, you do not own the file), `-ENOENT` (2), `-EROFS` (30), `-EACCES` (13, a directory on the way is not searchable). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Make a new file executable and check with [[sys_access]]:

```nasm
%include "io.inc"

cstr path, "/tmp/nk_chmod_demo.sh"

section .text
global _start
_start:
    sys_open path, O_WRONLY | O_CREAT | O_TRUNC, 0600o
    or_die "create"
    sys_close rax
    sys_access path, X_OK
    mov r15, rax
    print_lit "executable before: "
    print_sdec r15
    print_nl
    sys_chmod path, 0755o           ; rwxr-xr-x
    or_die "chmod"
    sys_access path, X_OK
    mov r15, rax
    print_lit "executable after:  "
    print_sdec r15
    print_nl
    sys_unlink path
    sys_exit 0
```
```text
executable before: -13
executable after:  0
```

## Notes
- **Write modes in octal:** `0755o` or `0q755`. A plain `755` is decimal and gives nonsense permissions.
- **The umask does not apply** here: the bits are set exactly as given (unlike the `MODE` of [[sys_open]] and [[sys_mkdir]]).
- Only the owner (or root) may change the mode.
- The special bits are `04000o` (set-user-ID), `02000o` (set-group-ID) and `01000o` (sticky).

## Under the hood
```nasm
    ; sys_chmod path, 0755o  expands to:
    sys SYS_chmod, path, 493
```

## See also
- [[sys_umask]]
- [[sys_stat]], [[sys_fstatat]]: read the mode (`st_mode`)
- [[sys_access]]
- [[File and IO Constants]]
