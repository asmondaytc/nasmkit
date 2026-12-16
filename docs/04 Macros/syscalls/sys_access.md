---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_access

Check whether a file exists, or whether the program may read, write or execute it, without opening it.

**Syscall:** number 21 (`SYS_access`) · `man 2 access` · `int access(const char *pathname, int mode);`

## Syntax
```nasm
sys_access PATH, MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | NUL-terminated path | label, register |
| `MODE` | `F_OK` (0) exists; or an OR of `R_OK` (4), `W_OK` (2), `X_OK` (1) | immediate |

`F_OK`, `R_OK`, `W_OK` and `X_OK` are defined in `syscalls.inc` ([[File and IO Constants]]).
## Result
- `rax` = 0: the file exists and every requested permission is granted.
- `rax` = `-errno` otherwise: `-ENOENT` (2, does not exist), `-EACCES` (13, permission denied), `-EROFS` (30, write check on a read-only filesystem), `-ENOTDIR` (20), `-ELOOP` (40). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .rodata
passwd:  db "/etc/passwd", 0
missing: db "/no/such/file", 0

section .text
global _start
_start:
    sys_access passwd, R_OK
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "read  /etc/passwd: "
    print_sdec r15
    print_nl
    sys_access passwd, W_OK
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "write /etc/passwd: "
    print_sdec r15
    print_nl
    sys_access missing, F_OK
    mov r15, rax                ; save: print_lit overwrites rax
    print_lit "exists /no/such/file: "
    print_sdec r15
    print_nl
    sys_exit 0
```
Run as an ordinary user:
```text
read  /etc/passwd: 0
write /etc/passwd: -13
exists /no/such/file: -2
```

## Notes
- **Checks use the real user ID**, not the effective one. That is what set-user-ID programs need; ordinary programs do not see a difference.
- **Check-then-open is a race.** The file can change between `access` and [[sys_open]]. When you are going to open the file anyway, open it and handle the error.
- For root, `R_OK` and `W_OK` succeed on almost anything; `X_OK` still needs at least one execute bit.
- To learn the file type or size, use [[sys_stat]].
- [[sys_faccessat]] does the same check for a path relative to a directory descriptor.

## Under the hood
```nasm
    ; sys_access passwd, R_OK  expands to:
    sys SYS_access, passwd, 4
```

## See also
- [[sys_faccessat]]: the same, relative to a directory
- [[sys_stat]]: full file information
- [[sys_open]]
- [[sys_getuid]], [[sys_geteuid]]
- [[Errno Values]]
