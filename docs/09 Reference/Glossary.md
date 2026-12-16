---
tags: [reference]
---
# Glossary

Terms used throughout this vault, in alphabetical order. Each entry links to the note that explains it properly.

**ABI** (Application Binary Interface). The rules compiled code follows so that separately built pieces work together: which registers carry arguments, which a function must preserve, how the stack is aligned. Linux x86-64 uses the *System V AMD64 ABI*. See [[Registers and Calling Conventions]].

**Alternate screen.** A second screen buffer in the terminal that full-screen programs switch to, so that the shell's contents reappear when they exit. [[term_alt_screen]], [[term_main_screen]].

**ANSI escape sequence.** Bytes starting with ESC (27) that a terminal interprets as commands instead of text: move the cursor, change colours, clear the screen. [[term_ansi.inc]].

**argc, argv, envp.** The argument count, the array of argument strings, and the array of environment strings a program starts with. At `_start` they are on the stack; in `main` they arrive in `edi`, `rsi`, `rdx`. [[Program Entry - _start vs main]].

**Assembler.** The program that turns assembly source into machine code in an object file: NASM. [[Building with nkbuild]].

**.bss.** The section for variables without an initial value; zero-filled at start, takes no space in the file. [[Sections and Data]].

**Callback.** A function of yours that a C library calls: a GTK signal handler, a `qsort` comparator. It must follow the ABI; write it with [[cfunc]] / [[cret]].

**Callee-saved / caller-saved.** A callee-saved (preserved) register keeps its value across a call: a function that uses it must restore it (`rbx`, `rbp`, `r12`–`r15`). A caller-saved (scratch) register may be changed by any call; the caller saves it if needed. [[Registers and Calling Conventions#Who saves what]].

**Clobber.** To overwrite a register as a side effect. "`print_lit` clobbers `rdx`." [[Clobbered Registers]].

**Condition (nasmkit).** The text after [[if|.if]], [[while|.while]], [[until|.until]], [[break|.break]] or [[continue|.continue]]: `rax u< rbx`, `qword [n] == 0`, `!zero`. It becomes `cmp`/`test` plus a conditional jump.

**C string.** See *NUL-terminated string*.

**Default rel.** A NASM directive that makes `[label]` operands RIP-relative. Set by [[syscalls.inc]]. [[Sections and Data#default rel]].

**DWARF.** The debug-information format that maps machine code back to source lines. `nkbuild` always generates it (`-g -F dwarf`). [[Debug Info and .nolist Macros]].

**ELF** (Executable and Linkable Format). The file format of Linux executables, object files and libraries. `nasm -f elf64` produces 64-bit ELF objects.

**Entry point.** The address where execution starts: `_start` for a program linked with `ld`; the C library's own `_start` (which then calls `main`) for a program linked with `gcc`. [[Program Entry - _start vs main]].

**equ.** Defines an assembler constant once: `len equ $ - msg`. Takes no memory. [[Sections and Data]].

**errno, -errno.** A number identifying why a system call failed (`ENOENT` = 2, "No such file or directory"). The kernel returns it negated in `rax`. [[Error Handling]], [[Errno Values]].

**Expansion.** The code a macro turns into when NASM's preprocessor processes a call to it. Shown in each macro note's *Under the hood* section.

**File descriptor (fd).** A small integer the kernel uses to identify an open file, pipe, socket or terminal. 0 = stdin, 1 = stdout, 2 = stderr; `open` and `socket` return new ones. [[File and IO Constants]].

**Flags (rflags).** Bits set by arithmetic and comparisons (zero, carry, sign, overflow) and tested by conditional jumps. No nasmkit macro preserves them.

**Immediate.** A constant written in the instruction itself: `mov eax, 5`, `push 1`. Macro arguments that are immediates must fit in a signed 32-bit value. [[How Macro Arguments Are Passed#The 32-bit immediate limit]].

**Include guard.** The `%ifndef NASMKIT_IO_INC` / `%define` / `%endif` wrapper in every layer, which makes including the same file twice harmless.

**Invoke.** Calling a function through nasmkit's [[invoke]] macro, which loads the arguments into the C argument registers, aligns the stack and calls.

**Label.** A name for an address. `name:` defines it; `name` in an instruction is the address, `[name]` the contents. A **local label** starts with a dot (`.loop`) and belongs to the last ordinary label. [[Sections and Data]].

**Layer.** One of nasmkit's include files (`syscalls.inc`, `io.inc`, `file.inc`, `term_ansi.inc`, `ccall.inc`, `ncurses.inc`, `gtk.inc`, `sdl2.inc`). Each has a note in `03 Layers`, e.g. [[io.inc]].

**libnasmkit.a.** The static library of `nk_*` routines behind the io, file and terminal macros. Linked into every program by `nkbuild`; only the routines used are copied in. [[libnasmkit Routines]].

**Linker.** The program that combines object files and libraries into an executable and fixes up addresses: `ld`, or `gcc` acting as a front end to `ld`. [[Building with nkbuild#Linking rules]].

**Little-endian.** The byte order of x86: the least significant byte is stored first. `dd 0x11223344` is the bytes `44 33 22 11`.

**Macro.** A named piece of source text with parameters that NASM's preprocessor substitutes before assembly. All nasmkit macros are listed in [[Macro Index]].

**.nolist.** A qualifier on a macro definition that attributes its whole expansion to the calling line in debug info and listings. All nasmkit macros have it. [[Debug Info and .nolist Macros]].

**Non-PIE.** An executable loaded at a fixed address, so absolute 32-bit addresses work. nasmkit programs are linked this way (`gcc -no-pie`). [[How Macro Arguments Are Passed#Labels and non-PIE linking]].

**NUL-terminated string.** A string that ends at the first 0 byte, with no separate length. What C functions and path arguments expect. [[Strings - Length vs NUL-terminated]].

**Object file (.o).** The assembler's output: machine code with unresolved references, not yet runnable. `nkbuild` keeps it in `build/`.

**Operand.** What an instruction works on: a register, an immediate, or a memory reference (`qword [rbx + 8]`).

**PIE** (Position-Independent Executable). An executable that can be loaded at any address; the default for `gcc`. It cannot contain absolute 32-bit addresses, so nasmkit does not use it.

**pkg-config.** A tool that prints the compiler and linker flags a library needs: `pkg-config --libs gtk+-3.0`. `nkbuild` uses it for the ncurses, GTK and SDL2 layers.

**Preprocessor.** The first stage of NASM, which handles `%include`, `%define`, `%macro`, `%if` and friends before assembly.

**Proc.** A function written with nasmkit's [[proc]] … [[endproc]]: named arguments and locals in an `rbp`-based stack frame, following the C calling convention. [[proc.inc]].

**Prologue / epilogue.** The instructions at the start and end of a function that set up and tear down its stack frame and save/restore registers. [[cfunc]] and [[cret]] are nasmkit's.

**ptrace.** The kernel interface debuggers use to control another process. [[Troubleshooting#edb or gdb cannot attach (ptrace)]].

**Raw mode.** A terminal mode in which keys are delivered one at a time, without echo or line editing. [[term_raw]], [[term_restore]].

**Red zone.** The 128 bytes below `rsp` that the ABI lets a function use without moving `rsp`. Any nasmkit macro overwrites it, because macros push. [[How Macro Arguments Are Passed#The stack below rsp]].

**Register.** A storage location inside the CPU. x86-64 has 16 general-purpose 64-bit registers and 16 SSE registers. [[Registers and Calling Conventions]].

**RIP-relative addressing.** A memory operand encoded as an offset from the current instruction pointer. Shorter than an absolute address and position-independent. [[Sections and Data#default rel]].

**.rodata.** The read-only data section: string literals, tables, constants. Writing to it crashes. [[Sections and Data]].

**Section.** A named part of a program with its own permissions: `.text`, `.rodata`, `.data`, `.bss`. [[Sections and Data]].

**Segmentation fault (SIGSEGV).** The signal a program receives when it accesses memory it may not: a null pointer, a write to `.rodata`, an aligned SSE access to a misaligned address. The shell shows exit status 139. [[Debugging with edb and gdb#Catching a segfault]].

**SGR** (Select Graphic Rendition). The ANSI escape `ESC[...m` that sets colours and text attributes. [[term_sgr]].

**Sign extension / zero extension.** Widening a value to more bits by copying its sign bit (`movsx`, `movsxd`, `cqo`) or by filling with zeros (`movzx`, and any write to a 32-bit register). [[Registers and Calling Conventions#Writing part of a register]].

**SSE.** The x86 instruction set extension that provides the `xmm` registers and scalar/vector floating-point instructions. [[Doubles and SSE Registers]].

**Stack.** The memory area `rsp` points into, growing downwards. `push` stores and moves `rsp` down; `pop` loads and moves it up; `call` pushes the return address. [[Stack Alignment]].

**Stack alignment.** The rule that `rsp` is a multiple of 16 at every call to C code. [[Stack Alignment]].

**Stack frame.** The part of the stack that belongs to one running function: its saved `rbp`, return address, arguments stored there and local variables. In a [[proc]], `rbp` points into it, so arguments are at `[rbp-8]`… and stay put while `rsp` moves. [[local]].

**Static archive (.a).** A bundle of object files from which the linker copies only what a program uses. `libnasmkit.a` is one.

**stdin, stdout, stderr.** File descriptors 0, 1 and 2: standard input, output and error output. `STDIN`, `STDOUT`, `STDERR` in [[syscalls.inc]].

**struc / istruc.** NASM directives for defining structure field offsets and initialised instances. [[Sections and Data#struc and istruc]].

**System call (syscall).** A request to the Linux kernel, made with the `syscall` instruction. [[Linux System Calls]].

**System V AMD64 ABI.** See *ABI*.

**Template.** A starting program in `templates/`, copied by `nknew`. [[Starting a Program with nknew]].

**.text.** The code section. [[Sections and Data]].

**Variadic function.** A C function with a variable number of arguments, like `printf`. It needs `al` = the number of `xmm` registers used; [[ccall]] and [[ccallf]] set it.

**xmm registers.** The 16 SSE registers `xmm0`–`xmm15`, used for floating point. All are caller-saved. [[Doubles and SSE Registers]].

## See also
- [[Home]]
- [[Macro Index]]
- [[Troubleshooting]]
