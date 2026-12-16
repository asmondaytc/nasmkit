---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getgid

Get the real group ID of the user who started the program.

**Syscall:** number 104 (`SYS_getgid`) · `man 2 getgid` · `gid_t getgid(void);`

## Syntax
```nasm
sys_getgid
```

## Parameters
None.

## Result
- `rax` = the real group ID (the user's primary group). This call cannot fail.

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
    print_lit "gid "
    print_udec rbx
    print_nl
    sys_exit 0
```
```text
gid 1000
```

## Notes
- This is only the **primary** group. The supplementary groups (those listed by the `groups` command) come from `getgroups` (number 115) through [[sys]].
- Group names live in `/etc/group`; there is no syscall for them.

## Under the hood
```nasm
    ; sys_getgid  expands to:
    mov eax, 104
    syscall
```

## See also
- [[sys_getegid]], [[sys_getuid]], [[sys_geteuid]]
