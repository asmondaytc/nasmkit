---
tags: [macro, layer/debug]
layer: "[[debug.inc]]"
---
# dump_regs

Print every general-purpose register and the flags to stderr, with the source file and line, and change **nothing**: no register, no flag. A quick look inside the machine without starting a debugger.

## Syntax
```nasm
dump_regs
```

## Parameters
None.

## Result
Five lines on stderr:
```text
--- registers at FILE:LINE ---
rax …  rbx …  rcx …  rdx …
rsi …  rdi …  rbp …  rsp …
 r8 …   r9 …  r10 …  r11 …
r12 …  r13 …  r14 …  r15 …
flags XXXX  [CPAZSTIDO]
```
- Every register in 16-digit hex. `rsp` is the value it had **before** `dump_regs`.
- `flags` is the low 12 bits of RFLAGS in hex, then one position per flag: `C` (carry), `P` (parity), `A` (auxiliary), `Z` (zero), `S` (sign), `T` (trap), `I` (interrupts enabled, always set in user programs), `D` (direction), `O` (overflow). A `-` means the flag is clear. See [[Flags Register]].

## Registers
- **Clobbers:** nothing, flags included
- **Preserves:** everything

## Example
```nasm
; dump.asm - dump_regs shows every register and changes none
%include "debug.inc"

section .text
global _start
_start:
    mov rax, 42
    mov rbx, -1
    mov r12, 0x1234
    cmp rax, 100                ; 42 - 100: sets CF and SF
    dump_regs
    jb .still_below             ; the flags are unchanged
    sys_exit 1
.still_below:
    sys_exit 0
```
```text
--- registers at /home/you/asm/dump.asm:11 ---
rax 000000000000002a  rbx ffffffffffffffff  rcx 0000000000000000  rdx 0000000000000000
rsi 0000000000000000  rdi 0000000000000000  rbp 0000000000000000  rsp 00007ffead4927e0
 r8 0000000000000000   r9 0000000000000000  r10 0000000000000000  r11 0000000000000000
r12 0000000000001234  r13 0000000000000000  r14 0000000000000000  r15 0000000000000000
flags 0287  [CP--S-I--]
$ echo $?
0
```
`42 - 100` borrows, so `C` (carry) and `S` (sign) are set, and `P` (parity of the low byte of the result). The `jb` after `dump_regs` still sees the carry: the program exits with status 0.

## Notes
- It writes below `rsp` (it pushes 19 qwords and calls a routine). Code that keeps data below `rsp` (the "red zone", used by some compiled leaf functions, never by nasmkit code) would lose it.
- Output goes to stderr, so it does not mix into a program's real output when stdout is redirected: `./prog > out.txt` still shows the dump on the terminal.
- Works in `_start` and `main` programs and inside [[proc]] bodies. It needs no stack alignment.
- To look at memory as well, use gdb's `x` command (see [[Debugging with edb and gdb]]); `dump_regs` is for "what is in the registers at this line?".
- Lines are those of the source file as passed to NASM; nkbuild passes absolute paths.

## Under the hood
The macro pushes the file name, the line number, all 16 registers (with the original `rsp` computed by `lea`) and the flags (`pushfq`), calls `nk_dump_regs`, which formats the saved copies with [[print]]'s formatter, then pops everything back: `popfq` restores the flags, and the remaining stack adjustments use `lea rsp, [rsp + n]` rather than `add`, because `add` would change the flags again.

## See also
- [[assert]]
- [[Debugging with edb and gdb]]
- [[Registers and Calling Conventions]], [[Flags Register]]
