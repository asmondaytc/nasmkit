---
tags: [nasm, reference, preprocessor]
---
# Preprocessor String Functions

The preprocessor can measure, cut and join strings, turn numbers into text and text into tokens, before the assembler runs. NASM 3 offers two styles: the classic **directives** (`%strlen`, `%substr`, `%strcat`) that store a result in a macro, and **functions** (`%strlen(...)`, `%num(...)`, `%find(...)`…) that can be used anywhere in a line. Every result on this page was checked with `nasm -E` on NASM 3.01.

## Directives

| Directive | Effect | Example | Result |
|---|---|---|---|
| `%strlen NAME string` | NAME = length | `%strlen L 'hello'` | `5` |
| `%substr NAME string, pos` | NAME = **one** character at pos (1-based) | `%substr S 'hello', 2` | `'e'` |
| `%substr NAME string, pos, len` | NAME = len characters from pos | `%substr S 'hello', 2, 3` | `'ell'` |
| `%substr` with negative len | stop that many characters before the end (−1 = to the end) | `%substr S 'hello', 2, -2` | `'ell'` |
| `%strcat NAME s1, s2, ...` | NAME = the strings joined | `` %strcat C 'ab', "cd", `e\n` `` | `` `abcde\n` `` |

- The string argument may be a macro that expands to a string: `%define W 'xyz'` / `%strlen L2 W` gives 3.
- `%strcat` picks a quote style that can hold the result; with a backquoted part it produces a backquoted string.
- Lengths count bytes, not characters: `%strlen L 'é'` is 2 in a UTF-8 file.

## Functions

| Function | Returns | Example | Result |
|---|---|---|---|
| `%str(text)` | the text as a quoted string | `%str(x, y)` | `'x, y'` |
| `%strcat(s, ...)` | strings joined | `%strcat("a", 'b"c')` | `'ab"c'` |
| `%strlen(s)` | length | `%strlen("hello")` | `5` |
| `%substr(s, pos [, len])` | substring; **default len is the rest** | `%substr("hello", 2)` | `'ello'` |
| `%find(s, a, b, ...)` | 1-based index of s in the list, 0 if absent | `%find("b", "a", "b", "c")` | `2` |
| `%findi(s, ...)` | same, ignoring case | `%findi("B", "a", "b", "c")` | `2` |
| `%count(...)` | number of arguments | `%count(a, b, c)` | `3` (`%count()` is 1) |
| `%eval(expr, ...)` | each expression evaluated to a number | `%eval(6*7)` | `42` |
| `%num(v [, digits [, base]])` | v as a string of digits | see below | |
| `%hex(v)` | v as a hex number token | `%hex(255)` | `0xff` |
| `%abs(v)` | absolute value | `%abs(-12)` | `12` |
| `%chr(n, ...)` | characters with these codes, as a string | `%chr(72, 105)` | `'Hi'` |
| `%ord(s [, pos [, count]])` | byte values of a string | `%ord("ABC")`, `%ord("ABC", 1, 3)` | `65`, `65,66,67` |
| `%tok(s)` | the string's contents as tokens | `%tok("mov eax, 1")` | `mov eax, 1` |
| `%map(macro, a, b, ...)` | macro applied to each argument | `%map(sq, 1, 2)` with `%define sq(x) ((x)*(x))` | `((1)*(1)),((2)*(2))` |
| `%null(...)` | nothing; the arguments are dropped | `1 %null(junk) + 1` | `1 + 1` |
| `%b2hs(s)` | bytes to a hex string | `%b2hs("AB")` | `'4142'` |
| `%hs2b(s)` | hex string to bytes (spaces allowed) | `%hs2b("68 69")` | `'hi'` |
| `%cond(expr, a, b)` | a if expr is non-zero, else b | `%cond(0, "yes", "no")` | `"no"` |
| `%sel(n, a, b, ...)` | the n-th argument (1-based) | `%sel(2, "x", "y", "z")` | `"y"` |
| `%pathsearch(file)` | the file's path as found on the include path | `%pathsearch("io.inc")` | `'/…/include/io.inc'` |
| `%realpath(file)` | the absolute path | `%realpath("f.asm")` | `'/tmp/…/f.asm'` |
| `%depend(file)` | the file name; also adds it to the `-M` dependency list | used by `incbin` | |
| `%is…(...)` | 1 or 0; see [[Conditional Assembly#Function forms]] | `%isnum(3)` | `1` |

Function names are case-insensitive (`%STRLEN(...)` works). Note the two `%substr`s differ: the **directive** takes one character by default, the **function** takes the rest of the string.

`%selbits` also exists but returned nothing in every test; it is not documented here.

### %num in detail

`%num(value, digits, base)` formats value as **unsigned** 64-bit:

| Call | Result | Rule |
|---|---|---|
| `%num(255)` | `'255'` | decimal, as many digits as needed |
| `%num(255, 4, 16)` | `'00ff'` | positive digits: exactly that many, zero-padded |
| `%num(12345, 3)` | `'345'` | …and truncated from the left |
| `%num(255, -1, 16)` | `'ff'` | negative digits: as many as needed |
| `%num(0, 0)` | `''` | zero digits: no minimum, so 0 prints as nothing |
| `%num(255, 0, 2)` | `'11111111'` | binary |
| `%num(255, 0, -16)` | `'0xff'` | negative base: add a radix prefix (`0x`, `0b`, `0q`, `0d`) |
| `%num(-5)` | `'18446744073709551611'` | negative values are shown unsigned |

`%num` returns a **string**, usable in `db` or `%strcat`. `%eval` and `%hex` return **numbers**.

## Building strings into data

```nasm
; pstr.asm - strings built by the preprocessor
%include "io.inc"

%define NAME    "nasmkit"
%assign MAJOR   1
%assign MINOR   4

%strlen NAME_LEN NAME                          ; 7
%substr INITIAL  NAME, 1                       ; 'n'
%strcat BANNER   NAME, " v", %num(MAJOR), ".", %num(MINOR)
%if NAME_LEN > 16
  %error "NAME is too long"
%endif

section .rodata
banner:     db BANNER, 10                      ; "nasmkit v1.4"
banner_len  equ $ - banner
hexline:    db "id=", %num(0xBEEF, 8, -16), 10 ; "id=0x0000beef"
hexline_len equ $ - hexline
initial:    db "initial: ", INITIAL, 10

section .text
global _start
_start:
        sys_write STDOUT, banner, banner_len
        sys_write STDOUT, hexline, hexline_len
        sys_write STDOUT, initial, 11
        print_udec NAME_LEN
        print_nl
        sys_exit 0
```
```text
nasmkit v1.4
id=0x0000beef
initial: n
7
```

`%strlen` gives the preprocessor a length it can test with `%if`, which an `equ` length (`$ - msg`) cannot do.

## How NASM itself uses them

The standard `at` macro (used inside `istruc`) checks whether a field name starts with a dot:

```nasm
%imacro at 1-2+.nolist
%defstr %$member %1
%substr %$member1 %$member 1
%ifidn %$member1, '.'
...
```

and `incbin` is `%? %depend(%pathsearch(%1)),%2`: find the file on the include path, record it as a dependency, then call the primitive. nasmkit's [[term_fg]] uses `%defstr` to turn a colour number into its digits ([[Single-line Macros#Defining strings and tokens]]).

## See also
- [[Single-line Macros]]
- [[Numbers Characters and Strings]]
- [[Conditional Assembly]]
- [[Include Files and Search Paths]]
