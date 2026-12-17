---
tags: [moc]
aliases: [Index, Start Here]
---
# nasmkit

x86-64 Linux assembly with NASM, minus the busywork. nasmkit gives you:

- **macros** for Linux system calls, printing, files, strings, memory and collections, directories, threads, sockets, terminal control, and calls into C libraries (ncurses, GTK 3, Cairo, SDL2)
- a **runtime library** (`libnasmkit.a`) behind those macros, with no libc needed
- **one-command builds** (`nkbuild`, or [[nk]] `run`) that pick the linker and libraries by reading your source
- **templates** for new programs (`nknew`)
- **checks** at every build ([[nklint]]: registers changed by macros, wrong field sizes) and **unit tests** ([[test.inc]], `nk test`)
- an **editor workflow** in Lite XL: build, run, test, debug in the editor, edb or gdb ([[nkgdb]])

You write plain assembly. The macros remove boilerplate; they never hide what the machine does, and every one is documented down to the instructions it produces.

## Learn assembly: the course

New to x86-64 assembly, or rusty? The [[Course Overview|course]] goes from the first system call to a small game and full-screen terminal programs and SIMD in fifteen lessons (the last one on the everyday way of working: tests, nklint's warnings, the debugger in the editor), each with exercises whose solutions are tested programs in `course/`.

## Start here

1. [[Installation and Toolchain]]: what to install (`tools/nkcheck` lists what is missing), and `make install`
2. [[Your First Program]]: from an empty file to a running binary
3. [[Building with nkbuild]]: how programs are assembled and linked
4. [[Lite XL Workflow]] ([[Lite XL - Live Lint]], [[Lite XL - Symbols and Search]], [[Lite XL - Formatting and Snippets]], [[Lite XL - Debugging in the Editor]], [[Lite XL - Machine Code and Macros]], [[Lite XL - Tests and Output]]): F7 build, F5 run, F9 debug, F1 help on the word under the cursor, F12 go to definition
5. [[Starting a Program with nknew]]: templates for each kind of program
6. [[Debugging with edb and gdb]], starting with [[crash_report]]: a crash prints file, line and callers
7. [[Recipe - Structured Programs with proc]]: functions with named arguments, `.if` and `.while`, once the basics feel familiar
8. [[Multi-file Projects]]: when a program outgrows one file

> [!warning] The #1 pitfall: registers that do not survive a macro
> Every macro that calls the library or the kernel ([[print]], [[print_lit]], [[read_file]], [[invoke]] …) may change `rax`, `rcx`, `rdx`, `rsi`, `rdi` and `r8`–`r11`. Keep anything you still need in `rbx`, `rbp`, `r12`–`r15`, a [[local]] or memory:
> ```nasm
>     mov rcx, 3                  ; WRONG place for a value you still need
>     print "first\n"
>     print "rcx is now %d\n", rcx
>     mov rbx, 3                  ; RIGHT: rbx (and rbp, r12-r15) survive
>     print "first\n"
>     print "rbx is still %d\n", rbx
> ```
> ```text
> first
> rcx is now 4198795
> first
> rbx is still 3
> ```
> Even `rax` straight after `print_lit` holds the number of bytes written, not your value. Every example and application follows this rule; [[Clobbered Registers]] has the full table, and [[Troubleshooting#Wrong value after a macro (rax clobbered)]] the symptoms.

## Concepts worth reading once

The ideas that make the rest of the docs make sense:

- [[Registers and Calling Conventions]]: which register is for what, and who saves what
- [[Linux System Calls]] and [[Error Handling]]: how the kernel reports failure (`-errno`)
- [[How Macro Arguments Are Passed]]: why `sys_write rsi, rdi, rdx` is safe
- [[Clobbered Registers]]: what each macro family destroys. **Read this one first** (see the warning above).
- [[Program Entry - _start vs main]]: libc or no libc
- [[Strings - Length vs NUL-terminated]]
- [[Sections and Data]]: `.text`, `.data`, `.bss`, `db`, `equ`, `struc`
- [[Stack Alignment]]: why calls into C need a 16-byte aligned stack
- [[Doubles and SSE Registers]]: floating point for C calls and drawing
- [[Debug Info and .nolist Macros]]

## The layers

Each include file is a layer. Include only what a program needs.

| Layer | For | Links with |
|---|---|---|
| [[syscalls.inc]] | every Linux system call you commonly need, constants, `print_lit`, `cstr` | nothing (ld) |
| [[io.inc]] | printing numbers and strings, parsing numbers, error exits | nothing |
| [[fmt.inc]] | formatted output: `print "%s = %d\n", rsi, rax`, `eprint`, `fprint`, `sprint` | nothing |
| [[str.inc]] | compare, copy, search, split, trim strings; parse signed/hex numbers; copy and fill memory | nothing |
| [[heap.inc]] | dynamic memory without libc: `mem_alloc`, `mem_realloc`, `mem_free` (catches double frees) | nothing |
| [[vec.inc]] | growable arrays of numbers, pointers or structs | nothing |
| [[map.inc]] | hash maps from string keys to values: lookups, counting | nothing |
| [[buf.inc]] | a growable byte buffer: build output from strings, numbers and `buf_print`, write it with one call | nothing |
| [[ini.inc]] | configuration files: `[section]`, `key = value`, comments; values as text, numbers, yes/no, with defaults | nothing |
| [[file.inc]] | whole files in one call, lines from buffers and streams | nothing |
| [[term_ansi.inc]] | colors, cursor, full-screen terminal programs, raw keys, arrow keys, line input | nothing |
| [[dir.inc]] | directories, whole-tree walks (also on all cores, with data per directory), paths, shell patterns (`glob_match`), `remove_tree` (`rm -r`) | nothing |
| [[net.inc]] | TCP clients and servers: names (hosts file, DNS), `tcp_connect`, `tcp_listen`/`tcp_accept`, sending and receiving with timeouts | nothing |
| [[hash.inc]] | fingerprints: `xxh64` (fast, for finding equal data) and `sha256` (tamper-proof, SHA-NI when present), of memory, streams and files | nothing |
| [[thread.inc]] | threads without libc: `thread_start`/`thread_join`, a mutex, atomic operations, `parallel_for` over all cores, work queues | nothing |
| [[regex.inc]] | regular expressions: search, groups, whole-string checks, grep-style line search; no backtracking, so linear time on any pattern | nothing |
| [[spawn.inc]] | run other programs: wait, capture output, feed input, pipes, background jobs with time limits | nothing |
| [[args.inc]] | command-line arguments and environment variables (`arg`, `env_get`) | nothing |
| [[opts.inc]] | command-line options from a table: one line per option, `opts_parse` reads them, `-h` help and precise messages for free | nothing |
| [[time.inc]] | clocks, `sleep_ms`, dates (`time_format`, UTC) | nothing |
| [[random.inc]] | random numbers: seeded or from the OS, unbiased ranges, doubles | nothing |
| [[debug.inc]] | `dump_regs` (changes nothing) and `assert` | nothing |
| [[test.inc]] | unit tests for your code: `testcase "name"`, `expect_eq`, `expect_str` ...; each test in its own process; `nk test` | nothing |
| [[simd.inc]] | which SIMD extensions the CPU and OS support (`cpu_has`, `cpu_require`) | nothing |
| [[ccall.inc]] | calling any C function, callbacks, `main` | libc (gcc) |
| [[proc.inc]] | functions with named arguments and locals (`proc`, `invoke`), `.if`/`.while`/`.repeat` | nothing |
| [[ncurses.inc]] | curses terminal UIs | ncursesw |
| [[gtk.inc]] | GTK 3 windows and widgets, Cairo drawing | gtk+-3.0 |
| [[sdl2.inc]] | SDL2 windows, rendering, input, games | sdl2 |
| [[game.inc]] | text (a pixel font) and sound effects for SDL2 games | sdl2 |

Every macro has its own note. The full alphabetical list is in [[Macro Index]]. Constant tables are under `05 Constants`, for example [[Syscall Numbers]] and [[Errno Values]]. The runtime routines are in [[libnasmkit Routines]].

## The NASM language

[[NASM Language Guide]] is a complete guide to the assembler itself: [[NASM Syntax Basics]], [[Labels and Symbols]], [[Effective Addresses]], [[Data Definition Pseudo-instructions]], [[Sections and Directives]], [[Structures and Alignment]], and the preprocessor ([[Single-line Macros]], [[Multi-line Macros]], [[Conditional Assembly]], [[Repetition]]). For reading compiler output, see [[GAS vs NASM Syntax]].

## The instruction set

[[x86-64 Instruction Set]] is the reference for every instruction a user-mode program uses, grouped by purpose, with a note for each one. Read these first:

- [[Flags Register]] and [[Condition Codes]]: how `cmp` and `jcc` work together
- [[Addressing Modes]] and [[Operand Sizes and Zero Extension]]
- [[SSE and SSE2 Overview]] for floating point and SIMD, then [[AVX and AVX2]]
- [[CPU Feature Detection]] before you use anything newer than SSE2
- [[Instruction Performance Basics]]

The everyday ones: [[MOV]], [[LEA]], [[ADD]], [[SUB]], [[CMP]], [[Jcc]], [[CALL]], [[RET]], [[PUSH]], [[POP]], [[TEST]], [[AND]], [[XOR]], [[SHL]], [[IMUL]], [[IDIV]], [[MOVZX]], [[SYSCALL]], [[MOVSD]], [[ADDSD]].

## Learn by example

| Example | Shows |
|---|---|
| [[Example - hello]] | the smallest program: system calls, printing numbers, `argc` |
| [[Example - cat]] | files, read/write loops, short writes, errors that don't stop the program |
| [[Example - wc]] | the buffered line reader, counting, totals |
| [[Example - echo_server]] | sockets, `fork`, reaping children |
| [[Example - ansi_demo]] | colors, cursor, raw keyboard input |
| [[Example - curses_demo]] | ncurses with arrow keys |
| [[Example - gtk_hello]] | GTK window, buttons, a callback |
| [[Example - paint]] | Cairo drawing, mouse events, doubles |
| [[Example - sdl_demo]] | SDL2 frame loop, events, animation |
| [[Example - http_get]] | a web client: name lookup, `tcp_connect` with a timeout, reading until the server closes |
| [[Example - sha256sum]] | a coreutils `sha256sum` clone: `sha256_file`, stdin, escaped names, errors |
| [[Example - par]] | a parallel job runner: `spawn_io`, `wait_any` with a timeout, `kill_pid`, `memfd_create` |

Ten complete applications, each a project of its own in `apps/`, show how the pieces fit in a real program:

| Application | Shows |
|---|---|
| [[Application - todo]] | a full-screen terminal to-do list: `proc`/`.if`, a `vec` of structs, safe file saving, arrow keys, line input (3 files) |
| [[Application - notes]] | a GTK text editor: buttons, shortcuts, file dialogs, unsaved-changes prompt (2 files) |
| [[Application - snake]] | an SDL2 game: fixed-step loop, turn queue, doubles, random food, test modes that check rules and picture (3 files) |
| [[Application - breakout]] | an SDL2 game with double-precision ball physics, a pixel font for the score, and a mode that checks the physics after every step (3 files) |
| [[Application - httpd]] | a static-file web server: fork per connection, keep-alive, directory listings, path traversal refused twice (`..` check and `openat2`), a configuration file (-c) (2 files) |
| [[Application - dupes]] | find files with identical contents on all cores: size, then hashes, then a byte comparison; hard links counted once; delete or hard-link the copies, by a rule or chosen on a full screen (5 files) |
| [[Application - nkdu]] | a disk usage browser like ncdu: the tree read on all cores with [[dir_walk_parallel]] and a progress thread, hard links counted once (a map), an ncurses browser, delete like `rm -r` with [[remove_tree]] (4 files) |
| [[Application - seek]] | search files for text (or a regular expression, `-E`) on all cores, like `grep -rnF`: [[dir_walk_parallel]], [[mem_find]] (SIMD), output kept together per file (1 file) |
| [[Application - ff]] | find files by name, type, size and depth: a small `find` built on `dir_walk` (1 file) |
| [[Application - view]] | a file viewer with search and highlighted matches: the ncurses.inc model program (3 files) |

## How do I…

- Print text with numbers in it: [[print]] (and [[sprint]] to build a string)
- Split, trim or compare text: [[next_token]], [[str_trim]], [[str_eq]] ([[str.inc]])
- [[Recipe - Structured Programs with proc]]
- [[Recipe - Read a File Line by Line]]
- [[Recipe - Process Command-Line Arguments]]
- [[Recipe - Command-Line Options]]: `-v`, `--jobs=4`, `-h` from a table ([[opts.inc]])
- [[Recipe - Interactive Terminal Program]]
- [[Recipe - GTK Application]] / [[Recipe - Drawing with Cairo]]
- [[Recipe - SDL2 Game Loop]]
- [[Recipe - TCP Server]]
- [[Recipe - TCP Client and Server]]: a line protocol with net.inc (names, timeouts, fork per client)
- [[Recipe - Test Your Code]]: `testcase`, `expect_eq`, `nk test`
- [[Recipe - Use All CPU Cores]]: `parallel_for`, measured speedups
- [[Recipe - Walk a Directory Tree]]: every file below a directory, with `dir_walk`
- [[Recipe - Run Other Programs]]: run, capture output, feed input, pipelines, time limits ([[spawn.inc]])
- [[Recipe - Run Another Program]]: the same with fork, execve and wait4 by hand
- [[Recipe - Allocate Memory]]
- [[Recipe - Dynamic Arrays]]: lists of records that grow
- [[Recipe - Count Words with a Map]]: counting and lookups with a hash map
- [[Recipe - Match Text with Regular Expressions]]: regex.inc from format checks to a grep with colors
- [[Recipe - Build Output in a Buffer]]: output of any size without fixed arrays, written in big pieces
- [[Recipe - Read a Config File]]: settings with defaults, line-numbered errors, unknown-key warnings
- Split a program into several files: [[Multi-file Projects]]
- [[Recipe - Measure Time and Sleep]]
- [[Recipe - Call Any C Function]]
- [[Recipe - Add a New Macro]]

## When something goes wrong

[[Troubleshooting]] lists real assembler, linker and runtime errors with their causes and fixes. [[Glossary]] explains the terms.

How fast is it? [[Benchmark - Assembly, C++ and Python]] compares the same program written in assembly, C++ and Python: size, start-up, speed and memory.

Day to day, [[nk]] does it all from one command: `nk new`, `nk run`, `nk watch` (build and run on every save), `nk test`, `nk doc NAME` (these notes in the terminal); [[nklint]] warns at every build where a register is read after a macro changed it, a struct field is accessed with the wrong size, or a pointer to one struct is used with another's field. [[nklist]] shows the machine code of every source line and what a macro line expands to; [[nkfmt]] lines up a source file in columns.

To look inside a running program: [[nkgdb]] is gdb with nasmkit commands (registers with changes marked, what a macro line expands to, heap blocks, Vec and Map contents, and an explanation of a crash), and `NK_HEAP_DEBUG=1` makes memory bugs crash at the faulty line ([[heap.inc#Debug mode: NK_HEAP_DEBUG=1]]).

## About these docs

This vault lives in `docs/` next to the code. `make test` runs `tools/doccheck`, which fails if a macro has no note, a link is broken or the [[Macro Index]] is out of date, and builds every complete program shown in a note. To add or change a note, see [[Writing the Docs]] and [[Running the Tests]].
