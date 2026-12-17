---
tags: [course, moc]
---
# Course Overview

**Learn x86-64 assembly with nasmkit**: fifteen lessons. Fourteen go from the first system call to a small game, full-screen programs and SIMD; the last one is about the everyday way of working: tests, warnings, the debugger. Each lesson explains a few ideas with real programs, then gives exercises; every example and every solution is a program in `course/` that `make test` builds and checks, so nothing here is untested.

The lessons build on each other. Early lessons work close to the machine on purpose (raw registers, `syscall`, hand-written loops) and then show the nasmkit macro that does the same job, so you know what the macros expand to before you rely on them.

## Lessons

| # | Lesson | You learn | You build |
|---|---|---|---|
| 1 | [[Lesson 01 - The First Program]] | what a program is to Linux, registers, `syscall`, `nkbuild`, then `print_lit` | hello, a program that exits with a chosen status |
| 2 | [[Lesson 02 - Data and Memory]] | sections, `db`/`dq`/`resb`, labels as addresses, `[ ]`, sizes, little-endian | printing bytes of memory, a table lookup |
| 3 | [[Lesson 03 - Arithmetic and Flags]] | `add` `sub` `imul` `div`, signed vs unsigned, the flags, `print_udec`/`print_sdec` | a unit converter, overflow experiments |
| 4 | [[Lesson 04 - Decisions and Loops]] | `cmp` + `jcc`, loops by hand, then `.if`/`.while`/`.repeat`; reading `gdb` | FizzBuzz, a multiplication table |
| 5 | [[Lesson 05 - Arrays and Strings]] | addressing modes, walking arrays, strings by hand (`strlen`), then `str.inc` | sum/min/max of an array, reverse a string |
| 6 | [[Lesson 06 - Functions and the Stack]] | `push`/`pop`, `call`/`ret`, the calling convention, then `proc`/`local`/`invoke`; recursion; `crash_report` | factorial, a recursive Fibonacci, debugging a crash |
| 7 | [[Lesson 07 - Files and Errors]] | `open`/`read`/`write`/`close`, `-errno`, `or_die`, `read_file`, line by line | a `head` clone, a line counter with error messages |
| 8 | [[Lesson 08 - Text In, Text Out]] | `print` formats, `sprint`, parsing numbers and words from input, `args.inc` | a calculator that reads expressions from stdin |
| 9 | [[Lesson 09 - Dynamic Memory and Data Structures]] | the heap (`mem_alloc`), `vec`, `map`, linked lists by hand | a word-frequency counter, a stack-based RPN calculator |
| 10 | [[Lesson 10 - The Terminal]] | raw mode, keys, cursor and colours, redrawing a screen | Conway's Game of Life in the terminal |
| 11 | [[Lesson 11 - Calling C and Floating Point]] | `ccall`/`ccallf`, libc and libm, `xmm` registers, double comparisons | a table of square roots and sines, a quadratic solver |
| 12 | [[Lesson 12 - A Game with SDL2]] | a window, the frame loop, fixed time steps, input, `game.inc` text and sound | a complete "catch the falling blocks" game |
| 13 | [[Lesson 13 - Full-screen Programs with ncurses]] | `ncurses.inc`: drawing anywhere, keys, menus, colors, scrolling lists; testing screens with tmux | a menu, a counter, a progress bar, a scrolling list |
| 14 | [[Lesson 14 - SIMD, Many Numbers at Once]] | `xmm`/`ymm` lanes, packed vs scalar, `pcmpeqb`/`pmovmskb`, vector loop + tail + horizontal sum, `cpuid` and `cpu_has`, timing, reading past the end safely | a vector sum and dot product, a byte counter 25× faster than a loop, an AVX2/SSE2 dispatcher, a page-safe `memchr` |
| 15 | [[Lesson 15 - The Everyday Loop]] | `nk run`/`test`/`watch`, unit tests with `test.inc`, reading nklint's warnings (clobbered registers, struct fields written with the wrong size), stepping through code in the editor's debugger | a tested parser for temperature readings, three bugs found by three different tools |

## How each lesson is laid out

- **Goal** and what you need from earlier lessons.
- The `course/` folder is in the nasmkit checkout, and `make install` copies it to `~/.local/share/nasmkit/course`. Copy a lesson folder somewhere of your own before you change its files.
- **Explanation** in short steps, each with a program you can run (`course/NN-name/*.asm`).
- **Exercises** (3–5), easy to harder. Try them before reading the solutions.
- **Solutions** at the end of the lesson, each a tested program in `course/NN-name/`.
- **Going further**: links into the reference part of this vault.

## Working through it

Open the lesson's folder in Lite XL, write your exercise as a new file next to the examples (`Ctrl+Alt+N`), press F7 to build and F5 to run. F1 on any macro or instruction opens its reference note. When something crashes, `crash_report` (lesson 6) points at the line.

In a terminal, [[nk]] does the same: `nk run ex_arith.asm` builds and runs (the lessons often write the two steps out, `nkbuild ex_arith.asm` and `./build/ex_arith`, so you see both), `nk watch ex_arith.asm` builds and runs again every time you save, and `nk doc print` shows a macro's note. Every build runs [[nklint]], which warns about a value a macro destroyed (lesson 3), a struct field written with the wrong size (lesson 9) and a few more mistakes ([[nklint]]); in Lite XL its warnings are underlined while you type. [[Lesson 15 - The Everyday Loop]] adds tests (`nk test`, F6) and the debugger in the editor (Ctrl+Shift+F9); it needs only lessons 1 to 9, so you can take it early.

To check your own solution against the expected output, run it and compare: `./build/ex_arith | diff - ex_arith.expected` (in `course/03-arithmetic`).

## See also
- [[Home]]: the reference part of the manual
- [[Your First Program]]: the quick tour, if you only want a taste
- [[Running the Tests]]: how `make test` checks every course program
