---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getegid

Get the effective group ID, used together with the supplementary groups for permission checks.

**Syscall:** number 108 (`SYS_getegid`) · `man 2 getegid` · `gid_t getegid(void);`

## Syntax
```nasm
sys_getegid
```

## Parameters
None.

## Result
- `rax` = the effective group ID. This call cannot fail.

## Registers
- **Clobbers:** rax (result), rcx, r11
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_getgid
    mov rbx, rax
    sys_getegid
    mov r12, rax
    print_lit "real gid "
    print_udec rbx
    print_lit ", effective gid "
    print_udec r12
    print_nl
    sys_exit 0
```
```text
real gid 1000, effective gid 1000
```

## Notes
- It differs from the real group ID ([[sys_getgid]]) only in set-group-ID programs (`chmod g+s`), which run with the file's group.
- New files get the effective group ID as their group (unless the directory has the set-group-ID bit).

## Under the hood
```nasm
    ; sys_getegid  expands to:
    mov eax, 108
    syscall
```

## See also
- [[sys_getgid]], [[sys_getuid]], [[sys_geteuid]]
