---
tags: [concept, debugging, macros]
---
# Debug Info and .nolist Macros

[[Building with nkbuild|nkbuild]] always assembles with `-g -F dwarf`, so every program carries a table that maps each instruction to a source file and line. gdb and other debuggers use it to show your source while the program runs. Every nasmkit macro is declared `.nolist`, which makes all the instructions a macro generates map to **the line that called the macro**, not to lines inside the `.inc` file.

## What -g -F dwarf gives you

- Breakpoints on source lines: `break prog.asm:42`.
- `next` and `step` move by source line.
- Backtraces and crash reports name the file and line: `_start () at /home/you/asm/crash.asm:9`.
- Symbols for your labels: `x/s &msg`, `break .loop`... (`break _start.loop`).

It costs nothing at run time: the debug info sits in separate sections of the file and is never loaded into memory. `strip build/prog` removes it if you want a smaller file.

`libnasmkit.a` is built with the same flags, so `step` into a `print_udec` lands in `lib/io.asm` with its source shown.

## What .nolist does

A macro definition can carry the `.nolist` qualifier:

```nasm
%macro print_udec 1.nolist
  __nk_load_c STDOUT, %1
  call nk_fput_udec
%endmacro
```

NASM then treats the whole expansion as part of the calling line, for two purposes:

1. **Line numbers in debug info.** Every instruction of the expansion is attributed to the line where you wrote `print_udec rbx`.
2. **Listing files.** `nasm -l prog.lst` shows the call and its bytes, but not the expansion.

A normal macro (without `.nolist`) is the opposite: each of its instructions is attributed to the **macro definition's** line.

## Seeing the difference

```nasm
; mac.asm - the same macro with and without .nolist
%include "io.inc"

%macro twice 1
    add %1, %1
    add %1, %1
%endmacro

%macro twice_nl 1.nolist
    add %1, %1
    add %1, %1
%endmacro

section .text
global _start
_start:
    mov rbx, 1
    twice rbx
    twice_nl rbx
    print_udec rbx
    print_nl
    sys_exit 0
```

```text
16
```

Stepping with `next` from line 17:

```text
(gdb) break mac.asm:17
Breakpoint 1 at 0x401000: file /home/you/asm/mac.asm, line 17.
(gdb) run
Breakpoint 1, _start () at /home/you/asm/mac.asm:17
17	    mov rbx, 1
(gdb) next
5	    add %1, %1
(gdb) next
6	    add %1, %1
(gdb) next
19	    twice_nl rbx
(gdb) next
20	    print_udec rbx
(gdb) next
1621	    print_nl
(gdb) next

22	    sys_exit 0
```

- `twice rbx` (no `.nolist`) took two steps, and gdb showed lines 5 and 6: the lines of the macro **definition**, with `%1` unexpanded. In a real program those lines are in an `.inc` file, and you would be stepping through `include/syscalls.inc` for every `sys_write`.
- `twice_nl rbx` took one step on line 19.
- `print_udec rbx` and `print_nl` are nasmkit macros, also one step each. (`16` and the newline are the program's output, mixed into gdb's.)

The listing (`nasm -l`) shows the same thing from the other side:

```text
    16                                  _start:
    17 00000000 BB01000000                  mov rbx, 1
    18                                      twice rbx
     5 00000005 4801DB              <1>  add %1, %1
     6 00000008 4801DB              <1>  add %1, %1
    19 0000000B 4801DB4801DB                twice_nl rbx
    20 00000011 6A01535E5FE8-               print_udec rbx
    20 00000017 (00000000)
```

## The trade-off

With `.nolist`, the debugger cannot show you the source lines *inside* a macro. When you want to see what a macro does:

- Use instruction stepping: `stepi` / `nexti` and `x/8i $pc` in gdb, or the CPU view in edb. The expansion is plain code: pushes, pops, a `mov eax, N` and a `syscall`, or a `call nk_*`.
- Look at the macro's note in this vault: each has an **Under the hood** section with the expansion.
- Or ask NASM for the preprocessed source: `nasm -E -I ~/development/nasmkit/include/ prog.asm | less` prints the program with every macro expanded.

## Your own macros

Add `.nolist` to your own macros once they work, so that they behave like nasmkit's in the debugger:

```nasm
; clamp.asm - a user macro with .nolist
%include "io.inc"

%macro clamp 3.nolist           ; clamp REG, LOW, HIGH  (LOW/HIGH: registers)
    cmp %1, %2
    cmovl %1, %2
    cmp %1, %3
    cmovg %1, %3
%endmacro

section .text
global _start
_start:
    mov r12, 0                  ; low
    mov r13, 100                ; high
    mov rbx, 150
    clamp rbx, r12, r13
    print_sdec rbx
    print_nl
    mov rbx, -7
    clamp rbx, r12, r13
    print_sdec rbx
    print_nl
    sys_exit 0
```

```text
100
0
```

(`cmov` cannot take an immediate, so `LOW` and `HIGH` must be registers or memory here.)

While you are still debugging a macro, leave `.nolist` off, so that `next` steps through its lines. [[Recipe - Add a New Macro]] has the full checklist.

The qualifier goes after the parameter count: `%macro NAME 2.nolist`, `%macro NAME 1-3.nolist 0, 0` (default values follow), `%macro NAME 1+.nolist`.

## See also
- [[Debugging with edb and gdb]]
- [[Building with nkbuild]]
- [[How Macro Arguments Are Passed]]
- [[Recipe - Add a New Macro]]
