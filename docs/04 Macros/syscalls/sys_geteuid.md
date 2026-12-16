---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_geteuid

Get the effective user ID: the identity the kernel uses for permission checks.

**Syscall:** number 107 (`SYS_geteuid`) · `man 2 geteuid` · `uid_t geteuid(void);`

## Syntax
```nasm
sys_geteuid
```

## Parameters
None.

## Result
- `rax` = the effective user ID. 0 means the program has root privileges. This call cannot fail.

## Registers
- **Clobbers:** rax (result), rcx, r11
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_getuid
    mov rbx, rax
    sys_geteuid
    mov r12, rax
    print_lit "real uid "
    print_udec rbx
    print_lit ", effective uid "
    print_udec r12
    print_nl
    cmp rbx, r12
    je .same
    print_lit "running set-user-ID", 10
.same:
    sys_exit 0
```
```text
real uid 1000, effective uid 1000
```

## Notes
- The effective ID differs from the real one ([[sys_getuid]]) when the executable has the set-user-ID bit (`chmod u+s`) and belongs to another user: the program then runs with the owner's rights.
- Programs that need root should test `sys_geteuid` for 0, not `sys_getuid`: `sudo` sets both, but a set-user-ID root program has only the effective ID 0.

## Under the hood
```nasm
    ; sys_geteuid  expands to:
    mov eax, 107
    syscall
```

## See also
- [[sys_getuid]], [[sys_getgid]], [[sys_getegid]]
