---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_rename

Rename or move a file or directory. If the new name already exists as a file, it is replaced in one atomic step.

**Syscall:** number 82 (`SYS_rename`) · `man 2 rename` · `int rename(const char *oldpath, const char *newpath);`

## Syntax
```nasm
sys_rename OLD, NEW
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `OLD` | NUL-terminated current path | label, register |
| `NEW` | NUL-terminated new path | label, register |

## Result
- `rax` = 0 on success.
- `rax` = `-errno` on failure: `-ENOENT` (2, `OLD` does not exist or a directory in `NEW` is missing), `-EXDEV` (18, different filesystems), `-EISDIR` (21, `NEW` is a directory but `OLD` is not), `-ENOTDIR` (20), `-ENOTEMPTY` (39, `NEW` is a non-empty directory), `-EACCES` (13), `-EBUSY` (16), `-EINVAL` (22, moving a directory into itself). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Replace a file safely: write a temporary file, then rename it over the old one. Readers see either the old contents or the new, never a half-written file.

```nasm
%include "io.inc"

section .rodata
tmpname: db "config.tmp", 0
final:   db "config.txt", 0
data:    db "key=value", 10
data_len equ $ - data

section .text
global _start
_start:
    ; write the new contents under a temporary name ...
    sys_open tmpname, O_WRONLY|O_CREAT|O_TRUNC, 0o644
    or_die "create"
    mov rbx, rax
    sys_write rbx, data, data_len
    or_die "write"
    sys_close rbx
    ; ... then swap it into place in one step
    sys_rename tmpname, final
    or_die "rename"
    print_lit "config.txt replaced", 10
    sys_exit 0
```
```text
config.txt replaced
```
`config.txt` then contains `key=value`.

## Notes
- **No moves across filesystems.** `-EXDEV` means the two paths are on different mounts (for example `/tmp` on tmpfs and your home directory). Copy and then [[sys_unlink]] instead.
- Keep the temporary file in the same directory as the target, so both are on the same filesystem.
- An existing `NEW` file is replaced silently. There is no "fail if exists" option in `rename`; `renameat2` (number 316) with `RENAME_NOREPLACE` (1) has one, through [[sys]].
- If `OLD` and `NEW` are the same file, nothing happens and the call succeeds.

## Under the hood
```nasm
    ; sys_rename tmpname, final  expands to:
    sys SYS_rename, tmpname, final
```

## See also
- [[sys_unlink]], [[sys_open]], [[sys_write]]
- [[write_file]]
