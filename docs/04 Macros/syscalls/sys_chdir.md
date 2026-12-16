---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_chdir

Change the current working directory of the program. Relative paths in later calls are resolved from the new directory.

**Syscall:** number 80 (`SYS_chdir`) · `man 2 chdir` · `int chdir(const char *path);`

## Syntax
```nasm
sys_chdir PATH
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | NUL-terminated directory path | label, register |

## Result
- `rax` = 0 on success.
- `rax` = `-errno` on failure: `-ENOENT` (2, does not exist), `-ENOTDIR` (20, not a directory), `-EACCES` (13, no search permission), `-ENAMETOOLONG` (36). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .rodata
tmp:  db "/tmp", 0
nope: db "/no/such/dir", 0

section .bss
cwd: resb 4096

section .text
global _start
_start:
    sys_chdir nope
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "chdir /no/such/dir: "
    print_sdec r15
    print_nl

    sys_chdir tmp
    or_die "chdir /tmp"
    sys_getcwd cwd, 4096
    print_lit "now in "
    print_cstr cwd
    print_nl
    sys_exit 0
```
```text
chdir /no/such/dir: -2
now in /tmp
```

## Notes
- **Only this process changes directory.** The shell that started the program stays where it was; that is why `cd` is built into shells.
- The working directory is inherited by children from [[sys_fork]] and kept across [[sys_execve]].
- To open files in another directory without changing the working directory, use [[sys_openat]] with a directory descriptor.

## Under the hood
```nasm
    ; sys_chdir tmp  expands to:
    sys SYS_chdir, tmp
```

## See also
- [[sys_getcwd]]
- [[sys_openat]]
- [[sys_mkdir]]
