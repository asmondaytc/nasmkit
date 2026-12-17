---
tags: [getting-started, tutorial]
---
# Your First Program

From an empty file to a running program: write it, build it with `nkbuild`, run it, then read it line by line. At the end, the same steps in Lite XL. You need the tools from [[Installation and Toolchain]].

## 1. Write the file

Make a directory for your programs and create `first.asm` in it:

```sh
mkdir -p ~/asm
cd ~/asm
```

```nasm
; first.asm - my first nasmkit program

%include "io.inc"

section .text
global _start

_start:
    print_lit "Hello, assembly!", 10

    mov rbx, 6                  ; rbx survives the macros below
    imul rbx, rbx, 7            ; rbx = 42
    print_lit "6 * 7 = "
    print_udec rbx
    print_nl

    sys_exit 0
```

## 2. Build it

```sh
~/development/nasmkit/tools/nkbuild first.asm
```

(Just `nkbuild first.asm` if you ran `make install`, which puts `nkbuild` in `~/.local/bin`, or if `tools/` is on your `PATH`.) `nkbuild` prints each command it runs, then the path of the result:

```text
+ nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I /home/you/development/nasmkit/include/ -I /home/you/asm/ -MD /home/you/asm/build/first.d -MT /home/you/asm/build/first.o -o /home/you/asm/build/first.o /home/you/asm/first.asm
+ ld -o /home/you/asm/build/first /home/you/asm/build/first.o /home/you/development/nasmkit/build/libnasmkit.a
built: /home/you/asm/build/first
```

Two steps happened:

1. **Assemble.** `nasm` turned the source into an object file, `build/first.o`. `-f elf64` is the Linux 64-bit object format, `-g -F dwarf` adds debug info, `-I` tells NASM where to find `io.inc`.
2. **Link.** `ld` combined the object file with `libnasmkit.a` (the routines behind `print_udec`) into the executable `build/first`. `ld` was chosen because the program starts at `_start` and needs no C library.

[[Building with nkbuild]] explains every rule. The output always goes into a `build/` directory next to the source.

## 3. Run it

```sh
./build/first
echo "exit status: $?"
```

```text
Hello, assembly!
6 * 7 = 42
exit status: 0
```

Build again without changing anything, and `nkbuild` notices:

```text
nkbuild: first is up to date
built: /home/you/asm/build/first
```

## 4. Line by line

```nasm
; first.asm - my first nasmkit program
```
A comment. Everything after `;` on a line is ignored.

```nasm
%include "io.inc"
```
Pastes in [[io.inc]], which itself includes [[syscalls.inc]]. Together they define the macros used below (`print_lit`, `print_udec`, `print_nl`, `sys_exit`), the constants (`STDOUT`, `O_RDONLY`, ...) and `default rel`. Lines starting with `%` are for NASM's preprocessor, which runs before the assembler proper.

```nasm
section .text
```
Everything after this goes into the `.text` section: the program's machine code, which is loaded read-only and executable. Data goes into `.data`, `.rodata` or `.bss` (see [[Sections and Data]]).

```nasm
global _start
```
Makes the label `_start` visible to the linker. `_start` is where Linux begins executing a program that has no C library. `nkbuild` sees that there is no `global main` and links with `ld`. See [[Program Entry - _start vs main]].

```nasm
_start:
```
A label: a name for the address of the next instruction.

```nasm
    print_lit "Hello, assembly!", 10
```
[[print_lit]] puts the bytes `Hello, assembly!` and a newline (byte 10) into the read-only data section and writes them to standard output with the `write` system call. The arguments are the same as for `db`: strings, numbers, or both.

```nasm
    mov rbx, 6                  ; rbx survives the macros below
    imul rbx, rbx, 7            ; rbx = 42
```
`mov` copies 6 into the 64-bit register `rbx`. `imul rbx, rbx, 7` multiplies `rbx` by 7 and stores the result in `rbx`. Why `rbx` and not `rax`? See step 5.

```nasm
    print_lit "6 * 7 = "
    print_udec rbx
    print_nl
```
[[print_udec]] prints a register (or an immediate, label or memory operand) as an unsigned decimal number. [[print_nl]] prints a newline.

```nasm
    sys_exit 0
```
Ends the program with exit status 0 (success). [[sys_exit]] is the `exit_group` system call. A program **must** end this way: there is nothing to return to from `_start`, and the CPU would run on into whatever bytes come next (a segmentation fault, in practice).

## 5. The mistake everyone makes once

Change the program to keep the number in `rax`:

```nasm
    mov rax, 6
    imul rax, rax, 7
    print_lit "6 * 7 = "
    print_udec rax
    print_nl
```

```text
Hello, assembly!
6 * 7 = 8
```

`print_lit` is a `write` system call, and a system call returns its result in `rax`: here the number of bytes written, 8 (`6 * 7 = ` is 8 bytes). Every nasmkit macro changes some registers. The rule of thumb:

- `rbx`, `rbp`, `r12`, `r13`, `r14`, `r15` survive **every** nasmkit macro.
- `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` may be changed by any macro.

Keep values you need across macro calls in the first group. [[Clobbered Registers]] has the full table per macro.

## 6. The same in Lite XL

With the plugin installed ([[Installation and Toolchain#Lite XL]]):

1. Start Lite XL in your programs directory: `lite-xl ~/asm` (or run the AppImage).
2. Press **Ctrl+Alt+N**. Pick the `plain` template, type `first` as the path and press Enter. Lite XL creates `~/asm/first.asm` from the template and opens it (see [[Starting a Program with nknew]]).
3. Edit the code: replace the `print_lit` line with the body of the program above.
4. Press **F7** to build. The file is saved first. The status bar shows `nasmkit: built /home/you/asm/build/first`.
5. Press **F5** to build and run. A terminal opens, runs the program and waits:
   ```text
   Hello, assembly!
   6 * 7 = 42

   [exit code 0] press Enter to close
   ```
6. Make a mistake on purpose: change `print_udec` to `print_udecc` and press F7. The status bar shows the error and the cursor jumps to the line:
   ```text
   nasmkit: build failed: /home/you/asm/first.asm:14: error: instruction expected, found `print_udecc rbx'  (Shift+F7 for full log)
   ```
   A misspelt macro name looks like an unknown instruction to NASM.
7. Press **Shift+F9** to open the program in gdb (through [[nkgdb]], in its TUI), or **F9** for edb. Continue with [[Debugging with edb and gdb]].

The status-bar and terminal texts above are quoted from the plugin's source (`editor/lite-xl/nasmkit.lua`); the error line itself is NASM's real output for this mistake. All keys and settings: [[Lite XL Workflow]].

## 7. Text and numbers in one line

The program above prints a fixed text. Most programs print values too. [[print]] from [[fmt.inc]] formats them like C's `printf`, in one call:

```nasm
; first_print.asm - text and numbers in one line with print
%include "syscalls.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mov rbx, [rsp]              ; argc (copied: macros may not use rsp)
    sys_getpid                  ; rax = this process's id
    print "Hello! I am process %d, argc is %d.\n", rax, rbx
    sys_exit 0
```

Run as `./build/first_print a b`:

```text
Hello! I am process 867809, argc is 3.
```

`%d` takes the next argument and prints it in decimal; the process id differs on every run. `argc` is copied into `rbx` first because macro arguments may not refer to `rsp` ([[How Macro Arguments Are Passed]]). [[print]] lists every conversion (`%s`, `%x`, `%f`…), widths and flags.

## Where to go next

- [[Starting a Program with nknew]]: templates for terminal, libc, ncurses, GTK and SDL2 programs
- [[Registers and Calling Conventions]] and [[Linux System Calls]]: the two ideas everything else builds on
- [[Error Handling]]: what to do when a system call fails
- [[print]] and [[str.inc]]: formatted output and everyday string work
- [[Example - hello]], [[Example - cat]]: complete small programs, explained

## See also
- [[Building with nkbuild]]
- [[Program Entry - _start vs main]]
- [[Strings - Length vs NUL-terminated]]
- [[Troubleshooting]]
