---
tags: [instruction, group/system]
---
# SYSCALL

Fast system call: switch to the kernel at the entry point the OS configured. Linux reads the call number from `rax` and arguments from `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9`, and returns the result in `rax`. The CPU itself **overwrites `rcx` and `r11`**.

**Forms:** `syscall` (`0F 05`) · **Extension:** base in 64-bit mode

## Operation
What the CPU does:
```text
rcx = rip of the next instruction      ; return address
r11 = RFLAGS                           ; saved flags
RFLAGS = RFLAGS and not IA32_FMASK     ; kernel-chosen mask (clears IF, TF, DF, AC ...)
switch to ring 0; rip = IA32_LSTAR     ; kernel entry point
```
The kernel returns with `sysret` (or `iret`), which restores `rip` from `rcx` and RFLAGS from `r11`.

What Linux adds (the x86-64 syscall ABI):

| Register | Role |
|---|---|
| `rax` | system call number in; result out (`-4095` … `-1` = `-errno`) |
| `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` | arguments 1–6 (note `r10`, not `rcx` as in C calls) |
| `rcx`, `r11` | destroyed (by the CPU, see above) |
| everything else | preserved, including the other general registers, `xmm`/`ymm` registers and the flags (restored from `r11`) |

## Flags
Restored from `r11` on return: the flags after `syscall` equal the flags before it.

## Examples
```nasm
    mov eax, 39             ; SYS_getpid
    syscall
after_sys:
    ; rax = pid, rcx = address of after_sys, r11 = RFLAGS before the syscall
```
Checked on this machine: `rcx` = `0x40100b`, the address of `after_sys`; `r11` = `0x203` and RFLAGS before the call (with `stc`) = `0x203`.

The nasmkit macros do the register setup for you:
```nasm
    sys_write STDOUT, msg, msg_len      ; loads rdi, rsi, rdx, then eax = 1, then syscall
    sys_exit 0
```
See [[sys_write]], [[sys]] (any call by number), and [[Linux System Calls]].

## Notes
- **`rcx` and `r11` are always clobbered**, even by a call that fails. Do not keep a loop counter in `rcx` across a system call or a `sys_*` macro. See [[Clobbered Registers]].
- **Errors** come back as `-errno` in `rax`, not as a flag: test with [[jerr]] or [[or_die]]. See [[Error Handling]].
- **The fourth argument is `r10`**, because `rcx` is taken by the return address. This is the classic difference from the C calling convention.
- `int 0x80` still reaches the kernel from 64-bit code, but it uses the **32-bit** ABI (different call numbers, `ebx`/`ecx`/`edx` arguments, 32-bit pointers). Never use it in 64-bit programs: pointers above 4 GiB, such as stack addresses, are truncated.
- `sysenter` is the 32-bit counterpart and is not used by 64-bit Linux programs. `sysret` is privileged and faults (`SIGSEGV`) in user mode.
- Some calls never return (`exit_group`, a successful `execve`) and some return twice (`fork`). See [[sys_exit]], [[sys_fork]], [[sys_execve]].
- The vDSO provides `clock_gettime`/`gettimeofday` without a `syscall`; nasmkit's [[sys_clock_gettime]] uses the real system call, which is slower but simpler.

## See also
- [[Linux System Calls]], [[Syscall Numbers]]
- [[sys]], [[syscalls.inc]]
- [[Registers and Calling Conventions]], [[Clobbered Registers]]
- [[Privileged Instructions]]
