---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getuid

Get the real user ID: the user who started the program.

**Syscall:** number 102 (`SYS_getuid`) · `man 2 getuid` · `uid_t getuid(void);`

## Syntax
```nasm
sys_getuid
```

## Parameters
None.

## Result
- `rax` = the real user ID. 0 is root. This call cannot fail.

## Registers
- **Clobbers:** rax (result), rcx, r11
- **Preserves:** everything else

## Example
Refuse to run as root:

```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_getuid
    test rax, rax
    jz .root
    mov rbx, rax
    print_lit "running as uid "
    print_udec rbx
    print_nl
    sys_exit 0
.root:
    fail "refusing to run as root"
```
```text
running as uid 1000
```

## Notes
- The **real** ID is who started the program. The **effective** ID ([[sys_geteuid]]) is what permission checks use; they differ only in set-user-ID programs such as `passwd`.
- For "am I allowed to do this?", test the effective ID, or try the operation and check the error. For "who is the user?", use the real ID.
- The user name is not available from a syscall: it lives in `/etc/passwd`.

## Under the hood
```nasm
    ; sys_getuid  expands to:
    mov eax, 102
    syscall
```

## See also
- [[sys_geteuid]], [[sys_getgid]], [[sys_getegid]]
- [[sys_access]]: checks use the real ID
