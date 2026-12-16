---
tags: [nasm, reference, preprocessor]
---
# Standard Macros and Predefined Symbols

NASM defines a set of macros before your source starts: the version, the file and line, the output format, the date and time, the current section and defaults, and a set of built-in functions. NASM 3 spells them `__?NAME?__`; the older `__NAME__` spellings still work as aliases. This note lists all of them as NASM 3.01 defines them, taken from a listing with `-Lbs` (which includes the built-in macro packages and every single-line definition).

## Naming: `__?NAME?__` and `__NAME__`

NASM 2.15 introduced names with `?` (`__?FILE?__`) so they cannot clash with C-style names in your code. Each old name is a `%defalias` of the new one:

```nasm
%defalias __FILE__ __?FILE?__
%defalias __SECT__ __?SECT?__
%defalias __float64__ __?float64?__
```

Both spellings work in 3.01. New code should use the `?` forms; nasmkit uses both (`__SECT__` in [[cstr]], `__?float64?__` in [[ccallf]]). `%aliases off` disables the old names. See [[Single-line Macros#%defalias]].

## Version

| Macro | Value in 3.01 |
|---|---|
| `__?NASM_MAJOR?__` | `3` |
| `__?NASM_MINOR?__` | `1` |
| `__?NASM_SUBMINOR?__` | `0` |
| `__?NASM_PATCHLEVEL?__` | `0` |
| `__?NASM_VERSION_ID?__` | `003010000h`: one byte each for major, minor, subminor, patch |
| `__?NASM_VER?__` | `"3.01"` (a string) |
| `__?NASM_SNAPSHOT?__` | defined only in snapshot builds |
| `__?NASM_HAS_IFDIRECTIVE?__` | `1`: `%ifdirective` is available |

Require a minimum version:

```nasm
%if __?NASM_VERSION_ID?__ < 0x02100000      ; 2.16.00.00
  %error "needs NASM 2.16 or later"
%endif
```

## Source position

| Macro | Value |
|---|---|
| `__?FILE?__` | the current file name as a string, as given on the command line or in `%include`: `'sm2.asm'`, or a full path when nkbuild passes one |
| `__?LINE?__` | the current line number |

Inside a multi-line macro, `__?LINE?__` is the line **in the macro definition**, not the line of the call: a `%warning` with `__?LINE?__` in a macro defined at line 10 and called at line 12 shows `LINE=10`.

## Output and mode

| Macro | Value with `nasm -f elf64 -g -F dwarf` |
|---|---|
| `__?OUTPUT_FORMAT?__` | `elf64` (a bare word, not a string; use `%str()` or `%defstr` to print it) |
| `__?DEBUG_FORMAT?__` | `dwarf`; not defined without `-g` |
| `__?BITS?__` | `64`; changes with `bits` |
| `__?PTR?__` | `qword`: the size keyword for a pointer in the current mode |
| `__?SECT?__` | the current section as a directive, starting as `[section .text]` (see [[Sections and Directives#Primitive and macro forms]]) |
| `__?DEFAULT?__` | `abs,fs:abs,gs:abs,nobnd`, or `rel,…` after `default rel` |
| `__?FLOAT?__`, `__?FLOAT_DAZ?__`, `__?FLOAT_ROUND?__` | `nodaz,near`, `nodaz`, `near`; changed by `float` |
| `__?PASS?__` | `2` in the final assembly pass, `3` with `-E` (preprocess only) |
| `__?SECTALIGN_ALIGN_UPDATES_SECTION?__` | `1`; `sectalign off` sets 0 so `align` stops raising section alignment |

Testing the format lets one include file serve several targets:

```nasm
%ifidn __?OUTPUT_FORMAT?__, elf64
  ; Linux x86-64
%elifidn __?OUTPUT_FORMAT?__, win64
  ; Windows
%endif
```

## Date and time

All describe the moment NASM started:

| Macro | Example |
|---|---|
| `__?DATE?__` | `"2026-12-15"` (local) |
| `__?TIME?__` | `"20:39:56"` |
| `__?DATE_NUM?__` | `20261215` |
| `__?TIME_NUM?__` | `203956` |
| `__?UTC_DATE?__`, `__?UTC_TIME?__` | same in UTC |
| `__?UTC_DATE_NUM?__`, `__?UTC_TIME_NUM?__` | |
| `__?POSIX_TIME?__` | `1797388796`: seconds since 1970 |

Using them makes the output differ on every build. `--reproducible` asks NASM to avoid run-to-run differences in its output ([[NASM Command Line]]).

## Environment variables: %!NAME

`%!NAME` expands to the value of the environment variable NAME, as bare text. Turn it into a string with `%defstr` or `%str()`:

```nasm
%defstr H %!HOME           ; H = '/home/ted'
db %str(%!USER)            ; db 'ted'
```

A variable that is not set warns: `` nonexistent environment variable `NOPE_VAR' [-w+pp-environment] ``. Test first with `%ifenv NAME` ([[Conditional Assembly]]).

## Built-in functions

Functions that look like macros but are implemented inside NASM:

| Group | Names | See |
|---|---|---|
| float to bits | `__?float8?__`, `__?float16?__`, `__?float32?__`, `__?float64?__`, `__?float80m?__`, `__?float80e?__`, `__?float128l?__`, `__?float128h?__`, `__?bfloat16?__` | [[Floating-point Constants]] |
| special floats | `__?Infinity?__`, `__?NaN?__`, `__?QNaN?__`, `__?SNaN?__` | [[Floating-point Constants]] |
| Unicode strings | `__?utf16?__`, `__?utf16le?__`, `__?utf16be?__`, `__?utf32?__`, `__?utf32le?__`, `__?utf32be?__` | [[Numbers Characters and Strings#Unicode string functions]] |
| integer log2 | `__?ilog2e?__`, `__?ilog2w?__`, `__?ilog2f?__`, `__?ilog2c?__` | [[Expressions and Operators#Special operators and functions]] |
| preprocessor | `%eval`, `%num`, `%hex`, `%str`, `%strcat`, `%strlen`, `%substr`, `%find`, `%findi`, `%count`, `%abs`, `%chr`, `%ord`, `%tok`, `%map`, `%null`, `%cond`, `%sel`, `%b2hs`, `%hs2b`, `%pathsearch`, `%realpath`, `%depend`, `%selbits` | [[Preprocessor String Functions]] |
| tests | `%is…` / `%isn…` for every `%if` form | [[Conditional Assembly#Function forms]] |

## Standard multi-line macros

These "directives" are macros in NASM 3.01's standard set (the listing marks them `%imacro`):

| Macro | Wraps | See |
|---|---|---|
| `section`, `segment` | `[section]`, and sets `__?SECT?__` | [[Sections and Directives]] |
| `absolute` | `[absolute]`, and sets `__?SECT?__` | [[Sections and Directives#absolute]] |
| `struc`, `endstruc`, `istruc`, `at`, `iend` | context stack + absolute + times | [[Structures and Alignment]] |
| `align`, `alignb`, `sectalign` | times / resb, section alignment | [[Structures and Alignment]] |
| `bits`, `use16`, `use32`, `use64` | `[bits]` | [[Sections and Directives#bits]] |
| `default`, `userel`, `useabs`, `usebnd`, `usenobnd` | `[default]` | [[Sections and Directives#default]] |
| `global`, `extern`, `static`, `common`, `required` | one primitive per list item | [[Sections and Directives#Symbol directives]] |
| `cpu`, `float` | `[cpu]`, `[float]` | [[Sections and Directives]] |
| `incbin` | `%depend(%pathsearch())` + primitive | [[Data Definition Pseudo-instructions#incbin]] |
| `osabi` | `[osabi]` | ELF OS/ABI field |

`%use` packages add more; see [[Include Files and Search Paths#Standard macro packages]].

## A complete example

```nasm
; predef.asm - NASM's predefined macros at work
%include "io.inc"

%if __?NASM_VERSION_ID?__ < 0x02100000
  %error "needs NASM 2.16 or later"
%endif

section .text
global _start
_start:
        print_lit "assembled by NASM ", __?NASM_VER?__, 10
        print_lit "file ", __?FILE?__, ", line "
        print_udec __?LINE?__
        print_nl
        print_lit "format ", %str(__?OUTPUT_FORMAT?__), ", ", %num(__?BITS?__), "-bit", 10
        print_lit "version id 0x", %num(__?NASM_VERSION_ID?__, 8, 16), 10
        sys_exit 0
```
```text
assembled by NASM 3.01
file /home/you/asm/predef.asm, line 13
format elf64, 64-bit
version id 0x03010000
```

(The file name is the full path because nkbuild passes an absolute path to NASM; yours will show your own directory.) [[print_lit]] takes any `db` list, so the string macros drop straight in.

## Seeing every definition

```sh
echo nop > e.asm
nasm -f elf64 -Lbs -l e.lst e.asm     # e.lst lists all standard macros and single-line definitions
```

See [[Listing Files and Preprocessor Output]].

## See also
- [[Single-line Macros]]
- [[Sections and Directives]]
- [[Floating-point Constants]]
- [[Conditional Assembly]]
- [[NASM Command Line]]
