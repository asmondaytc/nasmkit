---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_symlink

Create a symbolic link: a new name that refers to another path.

**Syscall:** number 88 (`SYS_symlink`) · `man 2 symlink` · `int symlink(const char *target, const char *linkpath);`

## Syntax
```nasm
sys_symlink TARGET, LINKPATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `TARGET` | the text the link will contain: the path it points to | label, register, `"string"` |
| `LINKPATH` | the name of the new link | label, register, `"string"` |

## Result
- `rax` = 0 on success.
- `rax` = `-errno`: `-EEXIST` (17, `LINKPATH` exists), `-ENOENT` (2, a directory in `LINKPATH` is missing), `-EACCES` (13), `-EPERM` (1, file system without links). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
Create a link to `/etc/hostname`, try again, and read it back:

```nasm
%include "io.inc"

cstr link, "/tmp/nk_symlink_demo"

section .bss
buf: resb 64

section .text
global _start
_start:
    sys_symlink "/etc/hostname", link   ; target first, then the new name
    mov r15, rax
    print_lit "symlink: "
    print_sdec r15
    print_nl
    sys_symlink "/etc/passwd", link     ; the name is taken
    mov r15, rax
    print_lit "again: "
    print_sdec r15
    print_lit "  (-EEXIST)", 10
    sys_readlink link, buf, 64
    or_die "readlink"
    mov rbx, rax
    print_lit "it points to "
    sys_write STDOUT, buf, rbx
    print_nl
    sys_unlink link                     ; removes the link, not the target
    sys_exit 0
```
```text
symlink: 0
again: -17  (-EEXIST)
it points to /etc/hostname
```

## Notes
- **Order: target first**, as in `ln -s TARGET LINKPATH`.
- **The target is stored as text and not checked.** A link to a path that does not exist is allowed (a dangling link).
- **A relative target is relative to the link's directory**, not to the current directory: `sys_symlink "data", "/tmp/x/link"` points to `/tmp/x/data`.
- [[sys_unlink]] removes the link itself, never the target. [[sys_readlink]] reads the stored text.

## Under the hood
```nasm
    ; sys_symlink "/etc/hostname", link  expands to:
    sys SYS_symlink, "/etc/hostname", link     ; the string goes to .rodata
```

## See also
- [[sys_readlink]]
- [[sys_unlink]], [[sys_rename]]
- [[sys_fstatat]]: `AT_SYMLINK_NOFOLLOW` looks at the link itself
