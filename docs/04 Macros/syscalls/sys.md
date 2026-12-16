---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys

Make any Linux system call by number, with up to six arguments. Every named syscall macro in [[syscalls.inc]] is a one-line wrapper around `sys`, and you can use it directly for the hundreds of calls that have no named macro.

**Syscall:** any · `man 2 syscall` · `long syscall(long number, ...);` · numbers: [[Syscall Numbers]] or `/usr/include/x86_64-linux-gnu/asm/unistd_64.h`

## Syntax
```nasm
sys NUMBER
sys NUMBER, ARG1
sys NUMBER, ARG1, ARG2, ARG3, ARG4, ARG5, ARG6
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NUMBER` | the system call number | immediate or `%define` constant (`SYS_getpid`, `39`); also a 32-bit register (`ebx`) or `dword [mem]`, because it becomes `mov eax, NUMBER` |
| `ARG1`–`ARG6` | the call's arguments, in the order of the C prototype in man section 2 | register, immediate (signed 32-bit), label, `qword [mem]` |

Give exactly as many arguments as the call takes. Arguments you leave out are not set to zero: the registers keep whatever they held. See [[How Macro Arguments Are Passed]].

## Result
- `rax` = the call's return value: a count, a descriptor, an address, or 0.
- `rax` in -4095..-1 means failure: it is `-errno`. Test it with [[jerr]] or [[or_die]]. See [[Error Handling]] and [[Errno Values]].

## Registers
- **Clobbers:** rax (result), rcx, r11 (destroyed by the `syscall` instruction), and the argument registers used: rdi, rsi, rdx, r10, r8, r9 for arguments 1–6
- **Preserves:** everything else

## Example
`getpgrp` (111) and `uname` (63) have no named macro, so define their numbers and call them with `sys`:

```nasm
%include "io.inc"

%define SYS_getpgrp  111         ; not in syscalls.inc: look it up and define it
%define SYS_uname     63

section .bss
uts: resb 6*65                  ; struct utsname: six 65-byte strings

section .text
global _start
_start:
    sys SYS_getpgrp             ; no arguments
    mov rbx, rax
    print_lit "process group: "
    print_udec rbx
    print_nl

    sys SYS_uname, uts          ; one argument: struct utsname *
    or_die "uname"
    print_lit "kernel: "
    print_cstr uts              ; sysname, offset 0
    print_lit " "
    print_cstr uts + 2*65       ; release, offset 130
    print_nl
    sys_exit 0
```
```text
process group: 1220273
kernel: Linux 7.3.6+deb14-amd64
```

## Notes
- **Finding a number:** `grep -w __NR_getpgrp /usr/include/x86_64-linux-gnu/asm/unistd_64.h`, or `ausyscall getpgrp` if the `auditd` tools are installed. The x86-64 numbers differ from 32-bit x86: do not use a table for `int 0x80`.
- **Name it:** write `%define SYS_getpgrp 111` once and use the name. `syscalls.inc` already defines the `SYS_*` numbers listed in [[Syscall Numbers]], and each of those has a macro, some under another name: `SYS_exit_group` is [[sys_exit]], `SYS_exit` is [[sys_exit_thread]], `SYS_newfstatat` is [[sys_fstatat]].
- **Argument order** is the C prototype order. The fourth argument goes in r10, not rcx (the C calling convention uses rcx, the kernel uses r10). `sys` handles that; it matters only if you write `syscall` by hand. See [[Linux System Calls]].
- **Immediates are 32-bit signed.** A larger constant (a 64-bit offset or a size of 2 GiB or more) must be put in a register first. NASM only warns ("signed dword exceeds bounds") and truncates it.
- **Memory operands need a size, and only `qword` works:** `sys 3, qword [fd]`. `dword [fd]` fails to assemble, because 64-bit code cannot push 32 bits. A file descriptor stored with `dd` must be loaded first: `mov eax, [fd]` then pass `rax`. A plain `[fd]` assembles as a qword push and reads 8 bytes, including whatever follows the `dd`.
- **No rsp-relative arguments:** the macro pushes the arguments, which moves rsp, so `[rsp + 8]` would read the wrong slot; it is refused at assembly time (`uses rsp`). Load such values into a register first.
- **libc wrappers differ:** a few C library functions are not the raw call. For example, the raw `brk` returns the new break (see [[sys_brk]]) and the raw `getcwd` returns a length (see [[sys_getcwd]]). The man pages note this in a section called "C library/kernel differences".
- Calls that return values the kernel never treats as errors (for example [[sys_getpid]]) never return -4095..-1, so you can skip the check.

## Under the hood
```nasm
    ; sys SYS_uname, uts  expands to:
    push uts              ; arguments are pushed in order ...
    pop rdi               ; ... and popped into rdi, rsi, rdx, r10, r8, r9
    mov eax, 63
    syscall
```
Because all arguments are pushed before any register is written, `sys 1, rsi, rdi, rdx` is safe: no argument is overwritten before it is read.

## See also
- [[Linux System Calls]]: how the `syscall` instruction works
- [[Syscall Numbers]]: the `SYS_*` constants
- [[Error Handling]], [[jerr]], [[or_die]]
- [[How Macro Arguments Are Passed]]
- [[Clobbered Registers]]
- [[Recipe - Add a New Macro]]: wrap a call you use often in a named macro
