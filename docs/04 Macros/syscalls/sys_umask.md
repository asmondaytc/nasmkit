---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_umask

Set the process's file-creation mask and get the old one. The mask removes permission bits from every file and directory the process creates.

**Syscall:** number 95 (`SYS_umask`) · `man 2 umask` · `mode_t umask(mode_t mask);`

## Syntax
```nasm
sys_umask MASK
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `MASK` | bits to remove from new files' modes, octal: `022o`, `077o` | immediate, register |

## Result
- `rax` = the previous mask. This call cannot fail.

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi
- **Preserves:** everything else

## Example
Create a file under mask `027`, then restore the previous mask:

```nasm
%include "io.inc"

cstr path, "/tmp/nk_umask_demo"

section .bss
st: resb Stat_size

section .text
global _start
_start:
    sys_umask 027o                  ; rax = the previous mask
    mov rbx, rax
    sys_open path, O_WRONLY | O_CREAT | O_TRUNC, 0666o
    or_die "create"
    sys_close rax
    sys_stat path, st
    mov r12d, [st + Stat.st_mode]
    print_lit "0666 with umask 027 gives mode 0"
    mov rax, r12                    ; print the 3 octal digits
    shr rax, 6
    and eax, 7
    print_udec rax
    mov rax, r12
    shr rax, 3
    and eax, 7
    print_udec rax
    mov rax, r12
    and eax, 7
    print_udec rax
    print_nl
    sys_umask rbx                   ; put the old mask back
    mov r15, rax
    print_lit "mask we replaced: "
    print_hex r15
    print_lit " (027 octal = 0x17)", 10
    sys_unlink path
    sys_exit 0
```
```text
0666 with umask 027 gives mode 0640
mask we replaced: 0x17 (027 octal = 0x17)
```

## Notes
- **There is no "get" call:** to read the mask, set a new one and set the returned value back.
- The mode of a new file is `MODE & ~MASK`: `0666o` with `022o` gives `0644o`, with `027o` gives `0640o`.
- The mask is inherited by children and kept across [[sys_execve]]. A shell usually starts you with `022o`.
- [[sys_chmod]] is not affected by the mask.

## Under the hood
```nasm
    ; sys_umask 027o  expands to:
    sys SYS_umask, 23
```

## See also
- [[sys_chmod]]
- [[sys_open]], [[sys_mkdir]], [[sys_mkdirat]]: the calls the mask applies to
- [[File and IO Constants]]
