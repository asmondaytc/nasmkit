---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_getpid

Get the process ID of the running program.

**Syscall:** number 39 (`SYS_getpid`) · `man 2 getpid` · `pid_t getpid(void);`

## Syntax
```nasm
sys_getpid
```

## Parameters
None.

## Result
- `rax` = the process ID, a positive number. This call cannot fail.

## Registers
- **Clobbers:** rax (result), rcx, r11
- **Preserves:** everything else

## Example
```nasm
%include "io.inc"

section .text
global _start
_start:
    sys_getpid
    mov rbx, rax
    print_lit "my pid is "
    print_udec rbx
    print_nl
    sys_exit 0
```
```text
my pid is 824696
```
(the number differs on every run)

## Notes
- **Save `rax` before printing text:** [[print_lit]] overwrites it. The example moves it to rbx first.
- After [[sys_fork]], the child gets a new PID; the parent's PID is unchanged. The fork result already tells the parent the child's PID.
- The parent's PID comes from `getppid` (number 110), which has no named macro: `sys 110`. See [[sys]].
- PIDs are reused after a process ends; do not keep one longer than you track the process.

## Under the hood
```nasm
    ; sys_getpid  expands to:
    mov eax, 39
    syscall
```

## See also
- [[sys_fork]], [[sys_kill]], [[sys_wait4]]
- [[sys]]: `getppid` and other calls without a macro
- [[Example - hello]]
