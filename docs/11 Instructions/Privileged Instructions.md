---
tags: [instruction, concept]
---
# Privileged Instructions

Some instructions control the whole machine: interrupts, page tables, I/O ports, model-specific registers, halting the CPU. The CPU runs the Linux kernel at privilege level 0 (ring 0) and your program at level 3 (ring 3). A privileged instruction executed in ring 3 raises a **general-protection fault** (`#GP`), and Linux delivers **`SIGSEGV`** to the process. The default action kills it: "Segmentation fault", exit status 139.

The reason is isolation. If any program could disable interrupts (`cli`), it could freeze the machine; if it could load `cr3`, it could read any other process's memory; if it could talk to I/O ports, it could reprogram the disk controller. All of these go through the kernel instead, via [[SYSCALL]].

## What faults
Each line was run on this machine as the only instruction of a tiny `_start` program (registers zeroed, stack valid).

| Instruction | Purpose (kernel use) | In a user program |
|---|---|---|
| `hlt` | stop the CPU until the next interrupt | `SIGSEGV` |
| `cli`, `sti` | disable / enable interrupts | `SIGSEGV` |
| `in al, dx`, `out dx, al`, `in al, 0x60`, `ins`/`outs` | I/O port access | `SIGSEGV` (IOPL is 0 and there is no I/O permission bitmap; `ioperm`/`iopl` system calls can grant access to root) |
| `lgdt`, `lidt`, `lldt`, `ltr` | load descriptor tables / task register | `SIGSEGV` |
| `mov rax, cr0`, `mov cr3, rax` | control registers (paging, protection) | `SIGSEGV` |
| `mov rax, dr0` | debug registers | `SIGSEGV` (use `ptrace` / gdb hardware watchpoints) |
| `rdmsr`, `wrmsr` | model-specific registers | `SIGSEGV` (root can use `/dev/cpu/*/msr`) |
| `invd`, `wbinvd` | invalidate / write back all caches | `SIGSEGV` |
| `invlpg [m]` | flush one TLB entry | `SIGSEGV` |
| `clts` | clear task-switched flag | `SIGSEGV` |
| `swapgs`, `sysret`, `iretq` | kernel entry/exit | `SIGSEGV` |
| `rdpmc` | read a performance counter | `SIGSEGV` here (the kernel can allow it; `perf` is the normal interface) |
| `monitor`, `mwait` | wait for a memory write | `SIGILL` here (not enabled for ring 3) |

Not privileged, though the names suggest it:

| Instruction | In a user program |
|---|---|
| `sgdt`, `sidt`, `sldt`, `smsw`, `str` | run without a fault. This CPU has UMIP (User-Mode Instruction Prevention), which makes them fault, and Linux then emulates them with dummy values for compatibility. Nothing useful comes back. |
| `rdtsc`, `rdtscp` | allowed (the kernel could forbid them; Linux does not by default). See [[RDTSC]] |
| `cpuid` | allowed. See [[CPUID]] |
| `pushf`/`popf` | allowed; `popf` silently ignores IF and IOPL. See [[PUSHF]] |
| `int 0x80` | allowed: it is the old 32-bit system-call gate. See [[SYSCALL]] |
| `rdfsbase`/`wrfsbase` etc. | allowed when the kernel enables FSGSBASE (Linux 5.9+, enabled here) |
| `clflush`, `clflushopt`, `clwb`, `prefetch*` | allowed |

## Example
```nasm
; priv.asm - try to halt the CPU from a user program
%include "io.inc"

section .text
global _start
_start:
    print_lit "trying hlt", 10
    hlt                         ; privileged: #GP in ring 3 -> SIGSEGV
    print_lit "not reached", 10
    sys_exit 0
```
```text
trying hlt
exit status: 139
```
(Run as `./build/priv; echo "exit status: $?"`; an interactive bash also prints `Segmentation fault`.)

In gdb you can tell a protection fault from a bad memory access by the signal details:
```sh
gdb -q -batch -ex run -ex 'x/i $pc' -ex 'p $_siginfo.si_code' ./build/priv
```
```text
Program received signal SIGSEGV, Segmentation fault.
_start () at /home/you/asm/priv.asm:8
8	    hlt                         ; privileged: #GP in ring 3 -> SIGSEGV
=> 0x401013 <_start+19>:	hlt
$1 = 128
```
`si_code` 128 (`SI_KERNEL`) with fault address 0 means a general-protection fault: a privileged instruction, a non-canonical address, or a misaligned [[CMPXCHG16B]] or `movaps` operand. A real bad pointer gives `si_code` 1 (`SEGV_MAPERR`, address not mapped) or 2 (`SEGV_ACCERR`, no permission) and the faulting address in `si_addr` (checked: a load from address 8 reported `si_code` 1, `si_addr` 0x8). See [[Debugging with edb and gdb]].

## Other user-mode faults and their signals
| Cause | CPU exception | Signal |
|---|---|---|
| privileged instruction, non-canonical address, misaligned SSE/`cmpxchg16b` operand | `#GP` | `SIGSEGV` (si_code 128) |
| unmapped or protected page | `#PF` | `SIGSEGV` (si_code 1 or 2) |
| unsupported or invalid instruction, `ud2`, `lock` misuse | `#UD` | `SIGILL` ([[UD2]], [[LOCK]]) |
| `int3`, trap flag | `#BP`, `#DB` | `SIGTRAP` ([[INT3]]) |
| integer divide by zero or quotient overflow | `#DE` | `SIGFPE` ([[DIV]]) |
| misaligned access with AC = 1 | `#AC` | `SIGBUS` ([[PUSHF]]) |
| unmasked SSE floating-point exception | `#XM` | `SIGFPE` |

## See also
- [[SYSCALL]], [[Linux System Calls]]: the legal way into the kernel
- [[UD2]], [[INT3]]
- [[Flags Register]]: IF and IOPL
- [[Process and Signal Constants]]
- [[x86-64 Instruction Set]]
