---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getcwd

Copy the absolute path of the current working directory into a buffer, as a NUL-terminated string.

**Syscall:** number 79 (`SYS_getcwd`) · `man 2 getcwd` · kernel: `long getcwd(char *buf, unsigned long size);` (the C library version returns `char *`)

## Syntax
```nasm
sys_getcwd BUF, SIZE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `BUF` | where to store the path | label, register |
| `SIZE` | size of the buffer in bytes; 4096 (`PATH_MAX`) is always enough | register, immediate |

## Result
- `rax` = the **length of the path including the terminating NUL**. The raw syscall does not return a pointer, unlike C's `getcwd()`.
- `rax` = `-errno` on failure: `-ERANGE` (34, buffer too small), `-ENOENT` (2, the current directory was deleted), `-EFAULT` (14). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

%define PATH_MAX 4096

section .bss
cwd: resb PATH_MAX

section .text
global _start
_start:
    sys_getcwd cwd, PATH_MAX
    or_die "getcwd"
    mov rbx, rax                ; length including the NUL
    print_lit "cwd: "
    print_cstr cwd
    print_lit " ("
    print_udec rbx
    print_lit " bytes with NUL)", 10
    sys_exit 0
```
```sh
cd /usr/share && /path/to/build/sys_getcwd
```
```text
cwd: /usr/share (11 bytes with NUL)
```

## Notes
- **The length counts the NUL.** To write the path with [[sys_write]], use `rax - 1` bytes, or print it with [[print_cstr]].
- `PATH_MAX` (4096, the longest path the kernel accepts) is not defined in `syscalls.inc`; [[dir.inc]] defines it.
- If the directory was removed while the program was in it, the call fails with `-ENOENT`.

## Under the hood
```nasm
    ; sys_getcwd cwd, PATH_MAX  expands to:
    sys SYS_getcwd, cwd, 4096
```

## See also
- [[sys_chdir]]: change the current directory
- [[print_cstr]]
- [[Strings - Length vs NUL-terminated]]
