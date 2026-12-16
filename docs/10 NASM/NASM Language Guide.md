---
tags: [moc, nasm]
aliases: [NASM Guide, NASM Reference]
---
# NASM Language Guide

A complete guide to the NASM assembler language as used for x86-64 Linux programs, written against **NASM 3.01** (`nasm -v`). Every example in these notes was assembled with that version, and every complete program was built with [[Building with nkbuild|nkbuild]] and run; error and warning messages are quoted exactly as NASM 3.01 prints them. Where NASM 3 behaves differently from older documentation, the notes say so.

For the CPU instructions themselves (what `mov`, `imul` or `addsd` do), see [[x86-64 Instruction Set]]. For nasmkit's macros, start at [[Home]].

## Reading order

New to NASM? Read these first, in order:

1. [[NASM Syntax Basics]]: lines, labels, operands, comments, case
2. [[Labels and Symbols]]: global, local `.x`, `..@`, `equ`, `$` and `$$`
3. [[Numbers Characters and Strings]]: every way to write a constant
4. [[Effective Addresses]]: memory operands, `default rel`, sizes
5. [[Data Definition Pseudo-instructions]]: `db`, `resb`, `times`, `incbin`, `equ`
6. [[Sections and Directives]]: `section`, `global`, `extern`, `align`, `default`

Then the preprocessor, which is where NASM is strongest:

7. [[Single-line Macros]]
8. [[Multi-line Macros]]
9. [[Conditional Assembly]]

## The language

| Note | Covers |
|---|---|
| [[NASM Syntax Basics]] | line format, statement kinds, comments, continuation, case sensitivity, identifiers, prefixes, NASM 3's silent operand sizes |
| [[Labels and Symbols]] | ordinary, local, `..@`, macro-local and context-local labels; `equ`; `$`, `$$`; special `..` symbols; forward references |
| [[Numbers Characters and Strings]] | bases, prefixes and suffixes, underscores, range checks, character constants, the three quote styles, backquote escapes, UTF-16/32 |
| [[Expressions and Operators]] | every operator with precedence, signed vs unsigned, relocatable expressions, `seg`/`wrt`, `ilog2` functions |
| [[Effective Addresses]] | base + index*scale + disp, NASM's rewrites, RIP-relative vs absolute, `default rel`, `rel`/`abs`, size keywords, `strict`, `fs:`/`gs:` |
| [[Data Definition Pseudo-instructions]] | `db`…`dz`, `?`, `resb`…`resz`, `times`, `dup`, `incbin`, `equ` |
| [[Floating-point Constants]] | float literal forms, sizes, `__?float64?__()`, infinities and NaNs, rounding and warnings |

## Program structure

| Note | Covers |
|---|---|
| [[Sections and Directives]] | `section` and its attributes, `[section]` vs `section` and `__SECT__`, `global`/`extern`/`common`/`static`/`required`, `bits`, `default`, `cpu`, `float`, `absolute`, `align`/`alignb`, `[warning]`, `%pragma` |
| [[Structures and Alignment]] | `struc`/`endstruc`, `istruc`/`at`/`iend`, matching C layouts, aligning data and code |
| [[Output Format ELF64]] | ELF sections, symbol types/sizes/visibility, weak symbols, relocations, `wrt ..plt`/`..got`, PIE vs non-PIE and why nasmkit uses non-PIE |

## The preprocessor

| Note | Covers |
|---|---|
| [[Single-line Macros]] | `%define`, `%xdefine`, `%idefine`, `%assign`, `%defstr`, `%deftok`, `%defalias`, `%undef`, parameters and modifiers, `%+`, `%[...]`, `%?` |
| [[Multi-line Macros]] | `%macro`, parameter ranges, defaults, greedy `+`, `%0`, `%00`, `%{a:b}`, `%rotate`, `%%` labels, `.nolist`, braces, overloading, `%unmacro`, `%exitmacro` |
| [[Conditional Assembly]] | `%if`/`%elif`/`%else`, every `%if…` test, `%is…()` functions, `%error`/`%warning`/`%fatal` |
| [[Repetition]] | `%rep`, `%exitrep`, counters, generated labels and tables |
| [[Preprocessor String Functions]] | `%strlen`, `%substr`, `%strcat`, and the NASM 3 functions `%num`, `%find`, `%chr`, `%tok`, `%map`… |
| [[Context Stack]] | `%push`/`%pop`/`%repl`, `%$labels`, structured-control-flow macros, `%arg`/`%local` |
| [[Include Files and Search Paths]] | `%include` and its search order, `-I`, include guards, `%pathsearch`, `%depend`, `%use` packages |
| [[Standard Macros and Predefined Symbols]] | `__?NASM_VER?__`, `__?FILE?__`, `__?LINE?__`, `__?BITS?__`, `__?OUTPUT_FORMAT?__`, dates, `%!ENV`, the standard macro set |

## Tools and diagnostics

| Note | Covers |
|---|---|
| [[NASM Command Line]] | every option: `-f`, `-g -F dwarf`, `-o`, `-l`/`-L`, `-E`, `-M` family, `-D`/`-U`/`-I`/`-P`, `-O`, `-w`/`-W`, `-X`, `--before`, `--limit-…` |
| [[Listing Files and Preprocessor Output]] | reading a listing column by column, `-L` flags, `-E` output and `%line` |
| [[NASM Warnings]] | every warning class with its default and exact message; the common errors and their fixes |
| [[GAS vs NASM Syntax]] | AT&T vs Intel, directive equivalents, `gcc -S -masm=intel`, `objdump -M intel`, translating compiler output |

## NASM 3.01 behaviour worth knowing

Things observed while writing these notes that differ from older NASM documentation or are easy to trip over:

- **Missing operand sizes are not an error.** `inc [rax]` assembles as `inc byte [rax]`, `add [rax], 5` as `add word [rax], 5`, without a warning. Always write the size. ([[NASM Syntax Basics#Always give a size when no register fixes it]])
- **Implicit absolute addressing warns.** Without `default rel` or `default abs`, every `[label]` gives `implicit DEFAULT ABS is deprecated`. ([[Effective Addresses#default rel]])
- **`label-redef-late` is an error**, usually a follow-on from an earlier error. ([[NASM Warnings]])
- **`..gotpcrel` is gone**: use `[rel sym wrt ..got]`. ([[Output Format ELF64#Special symbols for wrt]])
- **Includes are searched from the current directory, not from the including file's directory.** ([[Include Files and Search Paths#Where NASM looks]])
- **`%ifid`, `%ifnum`, `%ifstr` test only the first token.** ([[Conditional Assembly]])
- **New preprocessor functions**: `%num()`, `%hex()`, `%find()`, `%cond()`, `%sel()`, `%chr()`, `%ord()`, `%map()`, `%is…()` and more. ([[Preprocessor String Functions]])
- **`dup` works in data**: `db 3 dup (0)`. ([[Data Definition Pseudo-instructions#dup]])
- **Bugs met**: recursive `%rmacro` crashes NASM; `%clear define` hangs; `<=>` returns 0 for "less"; an unterminated `%macro` ends in an assertion panic. The relevant notes show the workarounds.

## How nasmkit uses NASM

The include files are a compact showcase of the preprocessor:

| Feature | Where in nasmkit | Explained in |
|---|---|---|
| `%rep %0` + `%rotate 1` | `__nk_load_sys`, `__nk_load_c` (argument loading) | [[Multi-line Macros#Walking a parameter list with %rotate]] |
| `%{2:-1}` | [[sys]], [[ccall]] | [[Multi-line Macros#Special parameters]] |
| `.nolist` on every public macro | all layers | [[Debug Info and .nolist Macros]] |
| `%%` labels | [[or_die]], [[print_lit]], [[cstr]] | [[Multi-line Macros#Macro-local labels]] |
| `[section .rodata]` … `__SECT__` | [[cstr]], [[print_lit]] | [[Sections and Directives#Primitive and macro forms]] |
| `%ifidni %1, xmm%[%%i]`, `%ifid` | [[ccallf]] | [[Conditional Assembly]] |
| `%assign` + `%defstr` | [[term_fg]] | [[Single-line Macros#Defining strings and tokens]] |
| `__?float64?__()` | [[ccallf]] | [[Floating-point Constants]] |
| `struc NkReader` | [[file.inc]] | [[Structures and Alignment]] |
| `default rel` | [[syscalls.inc]] | [[Effective Addresses#default rel]] |
| include guards | all layers | [[Include Files and Search Paths#Include guards]] |

## See also
- [[x86-64 Instruction Set]]
- [[Registers and Calling Conventions]]
- [[Sections and Data]]
- [[Building with nkbuild]]
- [[Troubleshooting]]
- [[Glossary]]
