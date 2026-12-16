---
tags: [layer]
---
# debug.inc

Two debugging aids that work without a debugger: a register dump that disturbs nothing, and run-time assertions.

```nasm
%include "debug.inc"
    dump_regs                        ; all registers + flags to stderr
    assert rax u< 100, "index in range"
```

## When to use it
- [[dump_regs]] when you want to see the registers at one line, especially in code that runs many times or where starting gdb is awkward (a full-screen program, a callback).
- [[assert]] to state what must be true at a point; it stops the program at the first broken assumption, with file and line.

## What it includes
- [[proc.inc]] (for the condition syntax of `.if`), and with it [[ccall.inc]], [[io.inc]] and [[syscalls.inc]]. The routines are in `lib/debug.asm` in `libnasmkit.a`.

## Macros
| Macro | What it does |
|---|---|
| [[dump_regs]] | print rax…r15, rsp and the flags with file:line; changes nothing |
| [[assert]] `COND [, "text"]` | if COND is false: print file:line and the text, stop with SIGABRT |

## Minimal program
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

## Notes
- Both print to stderr.
- Remove or comment out `dump_regs` lines when done; `assert`s can stay, they cost one compare and one jump.

## See also
- [[Debugging with edb and gdb]]
- [[Troubleshooting]]
