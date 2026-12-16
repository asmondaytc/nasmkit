---
tags: [nasm, reference, preprocessor]
---
# Single-line Macros

Single-line macros are named pieces of text that the preprocessor substitutes before assembly: constants (`%define STDOUT 1`), function-like macros (`%define KIB(n) ((n)*1024)`), counters (`%assign`), and strings and tokens built at assembly time (`%defstr`, `%deftok`). nasmkit's constants (`SYS_write`, `O_RDONLY`, `RED`…) are all single-line macros. For macros that expand to several lines, see [[Multi-line Macros]].

## Directive summary

| Directive | Defines | Expansion of the body | Case |
|---|---|---|---|
| `%define NAME body` | text macro | when **used** (lazy) | sensitive |
| `%idefine` | same | when used | insensitive |
| `%xdefine NAME body` | text macro | when **defined** (eager) | sensitive |
| `%ixdefine` | same | when defined | insensitive |
| `%assign NAME expr` | number | evaluated when defined | sensitive (`%iassign`: insensitive) |
| `%defstr NAME text` | quoted string of the text | when defined | sensitive (`%idefstr`) |
| `%deftok NAME 'string'` | the tokens inside a string | when defined | sensitive (`%ideftok`) |
| `%defalias NEW OLD` | NEW refers to whatever OLD is | — | sensitive (`%idefalias`) |
| `%undef NAME` | removes a macro | | |
| `%undefalias NAME` | removes an alias | | |
| `%clear` | removes all user macros | | see [[#Pitfalls]] |

From the command line: `-DNAME=value` is `%define NAME value`, `-DNAME` defines it as empty, `-UNAME` undefines. See [[NASM Command Line]].

## %define

```nasm
%define STDOUT      1
%define BUFSZ       4096
%define ARG1        rdi           ; any text, not only numbers
%define DEBUG                     ; defined, empty
```

- The body is the rest of the line, as tokens. It is not evaluated: `%define N 2+3` then `N*2` is `2+3*2` = 8. Put parentheses in the body: `%define N (2+3)`.
- A macro may be redefined at any time; the last definition wins.
- Names are case-sensitive. `%idefine` makes a case-insensitive one; defining both `k` and `K` warns: `` case insensitive definition of macro `K' will shadow sensitive macro `k' [-w+pp-macro-def-case-single] ``.
- An empty macro expands to nothing. `%warning E defined` with `%define E` prints `defined`: the `E` vanished.

### Lazy versus eager: %define and %xdefine

```nasm
%define  A 1
%define  B A+1        ; body is the text "A+1"
%xdefine C A+1        ; body is "1+1": A expanded now
%define  A 10
db B, C               ; nasm -E:  db 10+1, 1+1
```

`%define` expands its body each time the macro is used, so it sees later redefinitions. `%xdefine` freezes the body when it is defined. Use `%xdefine` to append to a macro (`%xdefine LIST LIST, item`); with `%define` that would refer to itself.

A macro that refers to itself is not expanded again: `%define X X+1` then `db X` gives `db X+1` (then an assembler error if `X` is not a label).

## Macros with parameters

```nasm
%define KIB(n)         ((n) * 1024)
%define CELL(row, col) ((row) * 8 + (col))
%define htons(x)  ((((x) >> 8) & 0xFF) | (((x) & 0xFF) << 8))   ; from syscalls.inc
```

- No space between the name and `(`.
- Parenthesise each parameter in the body and the whole body: `KIB(1+1)` must be `((1+1) * 1024)`, not `1+1 * 1024`.
- **Overloading by parameter count** is allowed: `%define f(x) x` and `%define f(x,y) x+y` coexist; `f(1)` and `f(1,2)` pick the right one. A count that matches no definition warns: `` single-line macro `f' exists, but not taking 2 parameters [-w+pp-macro-params-single] ``.
- The same name **without** parameters and **with** them is an error: `` macro `g' defined both with and without parameters [-w+error=pp-macro-def-param-single] ``.
- An argument containing a comma must be wrapped in braces: `f({1, 2})`.

### Parameter modifiers (NASM 2.15+ / 3.x)

A character before a parameter name in the definition changes how the argument is passed:

| Modifier | Meaning | Example | Result |
|---|---|---|---|
| `=x` | evaluate the argument as a number | `%define ev(=x) x` / `ev(2+3)` | `5` |
| `=x/x`, `/u`, `/s`, `/ux` | evaluate and print as hex, unsigned, signed, unsigned hex | `%define h(=x/x) x` / `h(255)` | `0xff` |
| `&x` | turn the argument into a quoted string | `%define s(&x) x` / `s(abc def)` | `'abc def'` |
| `&&x` | like `&`, but leave an already-quoted string as it is | `s2("abc")` | `"abc"` (with `&` it would be `'"abc"'`) |
| `+x` (last parameter) | greedy: takes the rest of the arguments, commas included | `%define gr(x, +y) x \| y` / `gr(1, 2, 3)` | `1 \| 2, 3` |

NASM's own functions use these: the built-in `%strlen(&&)`, `%eval(=+)`, `%hex(=+/ux)`. See [[Preprocessor String Functions]].

## %assign: numeric macros

```nasm
%assign i 5
%assign i i*2          ; i is now 10
%assign build 0
%assign build build + 1
```

`%assign` evaluates the expression **now** and stores the number. Use it for counters in `%rep` loops and anything `%if` compares. The expression must be a constant the preprocessor can compute: numbers and other macros, **not** labels or `equ` symbols (`` non-constant value given to `%assign' ``).

nasmkit uses it in [[ccall.inc]] to count arguments and loop over xmm registers:

```nasm
  %assign %%i 0
  %rep 16
    %ifidni %1, xmm%[%%i]
      %assign %%isxmm 1
    %endif
    %assign %%i %%i + 1
  %endrep
```

## Defining strings and tokens

`%defstr NAME text` makes NAME a quoted string of the (macro-expanded) text. `%deftok NAME 'string'` does the reverse: the string's contents become tokens.

```nasm
%assign N 7
%defstr S N                 ; S = '7'
%defstr G hello world       ; G = 'hello world'
%deftok T 'mov eax, 3'
T                           ; assembles mov eax, 3
```

nasmkit's [[term_fg]] family turns a colour number into its ANSI digits this way (from `term_ansi.inc`):

```nasm
%macro __nk_sgr_const 1.nolist
  %assign %%n %1            ; 30 + RED -> 31
  %defstr %%s %%n           ; '31'
  print_lit ESC, "[", %%s, "m"
%endmacro
```

`nasm -E` of `term_fg RED`: `..@8.s: db 27, "[", '31', "m"`.

> [!warning] A dot glues names together
> `.` is a valid identifier character, so `%defstr V MAJOR.MINOR` sees **one** identifier `MAJOR.MINOR` and gives `'MAJOR.MINOR'`, even if `MAJOR` and `MINOR` are macros. Expand each part explicitly: `%defstr V %[MAJOR].%[MINOR]` gives `'1.4'`.

## Building names: %+ and %[...]

`%+` pastes two tokens into one:

```nasm
%define prefix msg_
prefix %+ hello:            ; defines the label msg_hello
```

`%[...]` expands the macros inside it immediately and pastes the result into the surrounding text, without spaces:

```nasm
%[prefix]%[name]2:          ; my_counter2:   (with prefix = my_, name = counter)
movsd xmm%[%%i], [rsp]      ; xmm0, xmm1... from ccall.inc
```

`%[...]` does **not** evaluate arithmetic: with `i` = 10, `%[i+1]` gives `10+1`. Use `%eval(i+1)` or `%assign` for that.

## %? and %??

Inside a macro body, `%?` is the macro's name as it was **called**, and `%??` its name as it was **defined**. They differ only for case-insensitive macros:

```nasm
%idefine PQ2 %? %??
pq2                         ; nasm -E:  pq2 PQ2
```

NASM's own built-ins use `%?` to call the primitive of the same name (for example `incbin` and the float functions).

## %defalias

`%defalias NEW OLD` makes NEW another name for OLD, following later changes to OLD. NASM 3 uses aliases for its old macro names: `__FILE__` is an alias of `__?FILE?__`, `__SECT__` of `__?SECT?__`, `__float64__` of `__?float64?__`. `%ifdefalias NAME` tests for an alias. `%aliases off` disables alias lookup (then `__NASM_VER__` stays as text); `%aliases on` restores it.

## A complete example

```nasm
; smacro.asm - %define, %assign, %defstr and %+ at work
%include "io.inc"

%define VERSION_MAJOR 1
%define VERSION_MINOR 4
%defstr VERSION_STR %[VERSION_MAJOR].%[VERSION_MINOR] ; "1.4"
%define KIB(n)  ((n) * 1024)                       ; macro with a parameter
%define CELL(row, col)  ((row) * 8 + (col))        ; two parameters

%assign build 0
%assign build build + 41                           ; %assign evaluates now
%assign build build + 1

%define prefix  msg_
section .rodata
prefix %+ hello:  db "version ", VERSION_STR, 10    ; label msg_hello
msg_hello_len     equ $ - msg_hello

section .text
global _start
_start:
        sys_write STDOUT, msg_hello, msg_hello_len
        print_udec KIB(4)              ; 4096
        print_nl
        print_udec CELL(2, 3)          ; 19
        print_nl
        print_udec build               ; 42
        print_nl
        sys_exit 0
```
```text
version 1.4
4096
19
42
```

`nasm -E` shows the substitutions: `push ((4) * 1024)`, `push ((2) * 8 + (3))`, `push 42` (the pushes come from [[print_udec]]; see [[How Macro Arguments Are Passed]]).

## Single-line macros versus equ

| | `%define` / `%assign` | `equ` |
|---|---|---|
| Handled by | preprocessor | assembler |
| Can hold | any text | a number or address |
| Redefinable | yes | no |
| Visible to `%if`, `%rep` | yes | **no** |
| Can use labels, `$` | only as text | yes (`$ - msg`) |
| In the object file / debugger | no | yes (a symbol) |

## Pitfalls

- **Missing parentheses**: `%define TWO 1+1` then `TWO*3` is 4.
- **A trailing comment is part of nothing**: comments are stripped first, so `%define X 5 ; five` is fine.
- **Clashing names**: a `%define` named like a register or instruction (`%define count rcx`) silently changes every later use of that word, including in included files.
- **`%clear` with arguments hangs NASM 3.01**: plain `%clear` worked in tests, but `%clear define`, `%clear all` and `%clear macro` never returned (killed after 5 s). Avoid them.

## See also
- [[Multi-line Macros]]
- [[Preprocessor String Functions]]
- [[Conditional Assembly]]
- [[Standard Macros and Predefined Symbols]]
- [[Listing Files and Preprocessor Output]]: `nasm -E` to see expansions
- [[Recipe - Add a New Macro]]
