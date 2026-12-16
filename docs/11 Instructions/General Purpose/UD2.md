---
tags: [instruction, group/system]
---
# UD2

Undefined instruction, on purpose: always raises the invalid-opcode exception (`#UD`). Linux delivers **`SIGILL`** ("Illegal instruction", exit status 132). Use it to mark code that must never be reached.

**Forms:** `ud2` (`0F 0B`) · (`ud0`, `ud1` also exist and also always fault) · **Extension:** base

## Operation
```text
raise #UD (a fault): the saved rip points AT the ud2
```

## Flags
Not affected.

## Examples
```nasm
; ud.asm - mark code that must never run
%include "io.inc"

section .text
global _start
_start:
    print_lit "about to execute ud2", 10
    ud2                         ; raises #UD -> SIGILL
    print_lit "not reached", 10
    sys_exit 0
```
```text
about to execute ud2
exit status: 132
```
(Run as `./build/ud; echo "exit status: $?"`.) 132 = 128 + 4, and 4 is `SIGILL`; an interactive bash also prints `Illegal instruction`.

In gdb:
```text
Program received signal SIGILL, Illegal instruction.
_start () at /home/you/asm/ud.asm:8
8	    ud2                         ; raises #UD -> SIGILL
=> 0x401013 <_start+19>:	ud2
```
Unlike [[INT3]], `rip` points **at** the faulting instruction (it is a fault, not a trap), so it cannot be stepped over: `continue` delivers the `SIGILL` and the program dies.

Typical use, after a jump table range check or a call that cannot return:
```nasm
    cmp eax, 3
    ja  .impossible
    jmp [table + rax*8]
.impossible:
    ud2                     ; a bug if we ever get here
```

## Notes
- Compilers emit `ud2` for `__builtin_unreachable()`/`__builtin_trap()` and after calls to `noreturn` functions in some modes. If you see a `SIGILL` in code you did not write, look for one.
- Other ways to get `SIGILL`: an instruction your CPU does not support (an AVX-512 instruction on this Ryzen, for example), a [[LOCK]] prefix on a non-lockable instruction, or jumping into data. Check `x/i $pc` in gdb.
- [[CPU Feature Detection]] is how you avoid `SIGILL` from unsupported extensions.

## See also
- [[INT3]]: breakpoint, SIGTRAP
- [[Privileged Instructions]]: SIGSEGV from privileged instructions
- [[Debugging with edb and gdb]]
