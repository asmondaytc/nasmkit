---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_readlink

Read the target path stored in a symbolic link.

**Syscall:** number 89 (`SYS_readlink`) · `man 2 readlink` · `ssize_t readlink(const char *pathname, char *buf, size_t bufsiz);`

## Syntax
```nasm
sys_readlink PATH, BUF, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | the symbolic link | label, register, `"string"` |
| `BUF` | where to store the target text | label, register |
| `SIZE` | size of `BUF` | register, immediate |

## Result
- `rax` = the number of bytes stored. **No terminating NUL is added.**
- `rax` = `-errno`: `-EINVAL` (22, `PATH` is not a symbolic link), `-ENOENT` (2), `-EACCES` (13). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx
- **Preserves:** everything else

## Example
Read the current directory from the `/proc/self/cwd` link (run in `/tmp`), and try a directory that is not a link:

```nasm
%include "io.inc"

section .bss
buf: resb 256

section .text
global _start
_start:
    sys_readlink "/proc/self/cwd", buf, 255 ; the current directory
    or_die "readlink"
    mov rbx, rax                    ; rbx = length (no NUL is stored)
    mov byte [buf + rbx], 0         ; add one to print with print_cstr
    print_lit "cwd: "
    print_cstr buf
    print_nl
    sys_readlink "/etc", buf, 255   ; not a symbolic link
    mov r15, rax
    print_lit "/etc: "
    print_sdec r15
    print_lit "  (-EINVAL)", 10
    sys_exit 0
```
```text
cwd: /tmp
/etc: -22  (-EINVAL)
```

## Notes
- **Add the NUL yourself** if you want a C string: pass `SIZE` one less than the buffer and store 0 at `BUF + rax`, as the example does.
- **A full buffer may mean the text was cut.** If `rax` equals `SIZE`, retry with a larger buffer.
- Useful links in `/proc/self`: `exe` (the running program), `cwd` (current directory), `fd/N` (what descriptor N refers to).
- Only the link itself is read; the target is not checked or followed.

## Under the hood
```nasm
    ; sys_readlink "/proc/self/cwd", buf, 255  expands to:
    sys SYS_readlink, "/proc/self/cwd", buf, 255
```

## See also
- [[sys_symlink]]
- [[sys_getcwd]]: the current directory the usual way
- [[sys_fstatat]]
