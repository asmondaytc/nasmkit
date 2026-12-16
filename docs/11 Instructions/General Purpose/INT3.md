---
tags: [instruction, group/system]
---
# INT3

Breakpoint trap: a one-byte instruction (`CC`) that raises the debug-breakpoint exception. Under a debugger, execution stops there; without one, Linux sends the process **`SIGTRAP`**, which by default kills it ("Trace/breakpoint trap", exit status 133).

**Forms:** `int3` (`CC`) · (`int 3` is the two-byte `CD 03`, slightly different) · **Extension:** base

## Operation
```text
raise #BP (a trap): the saved rip points to the instruction AFTER the int3
```
Debuggers set breakpoints by temporarily replacing the first byte of an instruction with `CC`; being one byte, it fits over any instruction.

## Flags
Not affected (the kernel saves and restores them).

## Examples
```nasm
; brk.asm - a hard-coded breakpoint
%include "io.inc"

section .text
global _start
_start:
    print_lit "before int3", 10
    mov rbx, 42
    int3                        ; SIGTRAP: a debugger stops here
    print_lit "after int3", 10
    sys_exit 0
```
Run directly:
```sh
./build/brk; echo "exit status: $?"
```
```text
before int3
exit status: 133
```
133 = 128 + 5, and 5 is `SIGTRAP`. An interactive shell also reports the signal: bash prints `Trace/breakpoint trap` (plus `(core dumped)` if core dumps are enabled), fish prints `terminated by signal SIGTRAP`.

Under gdb the program stops at the `int3` and can be continued past it:
```sh
gdb -q -batch -ex run -ex 'info registers rbx rip' -ex continue ./build/brk
```
```text
before int3

Program received signal SIGTRAP, Trace/breakpoint trap.
_start () at /home/you/asm/brk.asm:10
10	    print_lit "after int3", 10
rbx            0x2a                42
rip            0x401019            0x401019 <_start+25>
after int3
[Inferior 1 (process 837038) exited normally]
```
`rip` already points past the `int3` (line 10), so `continue` resumes normally.

## Notes
- **Hard-coded breakpoints** are handy in a loop that runs a thousand times before the interesting case: `cmp rcx, 999` / `jne .skip` / `int3` / `.skip:`. Then `run` in gdb or edb and you land exactly there. See [[Debugging with edb and gdb]].
- **Remove them before shipping**: outside a debugger they kill the program.
- **`int3` vs `int 3`.** NASM assembles `int3` as `CC` and `int 3` as `CD 03`. Both raise `SIGTRAP` (checked). Prefer `int3`: it is one byte, the form debuggers themselves insert.
- To catch `SIGTRAP` in your own program (for example to implement an assertion that can be continued), install a handler with `rt_sigaction` via [[sys]].
- The trap flag (TF) produces the same signal after each instruction; see [[PUSHF]].

## See also
- [[UD2]]: the "must never execute" instruction (SIGILL)
- [[Debugging with edb and gdb]]
- [[Privileged Instructions]]: what faults in user mode
- [[Process and Signal Constants]]
