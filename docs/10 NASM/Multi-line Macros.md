---
tags: [nasm, reference, preprocessor]
---
# Multi-line Macros

A multi-line macro is a named block of lines with parameters. Every nasmkit macro ([[sys_write]], [[print_udec]], [[ccall]]…) is one. This note covers definition, parameter counts and ranges, defaults, greedy parameters, `%0`, `%00`, `%rotate`, macro-local labels, `.nolist`, brace grouping, `%{x:y}` ranges, condition-code parameters, overloading, `%unmacro` and `%exitmacro`. For one-line text substitution see [[Single-line Macros]].

## Defining and calling

```nasm
%macro NAME COUNT[.nolist] [defaults...]
    body, using %1, %2, ...
%endmacro

NAME arg1, arg2, ...
```

```nasm
%macro zero 1
  xor %1, %1
%endmacro

        zero eax            ; expands to: xor eax, eax
```

- Arguments are separated by commas. `%1`…`%9` are the first nine; `%10` and above also work (`%{10}` is the same).
- Macro names are case-sensitive; `%imacro` makes a case-insensitive one. NASM's own `section`, `global`, `struc` are `%imacro`s, which is why `SECTION .data` works.
- Calling with the wrong number of arguments warns and then fails, because NASM tries the line as an instruction:

```text
w.asm:3: warning: multi-line macro `m' exists, but not taking 1 parameter [-w+pp-macro-params-multi]
w.asm:3: error: instruction expected, found `m 1'
```

## Parameter counts

| Spec | Accepts | Example from nasmkit |
|---|---|---|
| `N` | exactly N | `%macro sys_write 3.nolist` |
| `A-B` | A to B | `%macro sys 1-7.nolist` (number + up to 6 args) |
| `A-*` | A or more | `%macro extern 1-*` (NASM's own) |
| `N+` | N, the last one **greedy** | `%macro die 1+.nolist`, `%macro cstr 2+.nolist` |
| `A-B+` | range, last greedy | `%macro at 1-2+` (NASM's `at`) |

### Defaults

Parameters beyond the minimum may get defaults, listed after the count:

```nasm
%macro sys_open 2-3.nolist 0          ; mode defaults to 0
  sys SYS_open, %1, %2, %3
%endmacro

%macro print_hex 1-2.nolist 1         ; io.inc: digits defaults to 1
```

Within the body, `%0` counts the defaults too: with `%macro rng 1-3 10, 20`, the call `rng 1` has `%0` = 3 and `%2` = 10, `%3` = 20.

An empty trailing argument (`d 1,`) is dropped with a warning: `` dropping trailing empty parameter in call to multi-line macro `d' [-w+pp-macro-params-legacy] ``.

More defaults than optional parameters (`%macro dm 1-2 5, 6`) warns: `` too many default macro parameters in macro `dm' [-w+pp-macro-defaults] ``.

### Greedy parameters

With `+`, the last parameter takes the rest of the line, commas included. That is how [[print_lit]] accepts any `db` list:

```nasm
%macro print_lit 1+.nolist
  __nk_lit STDOUT, %1
%endmacro

        print_lit "x = ", 34, "y", 34, 10     ; %1 is the whole list
```

### Grouping with braces

To pass an argument that contains a comma to a non-greedy parameter, wrap it in braces. The braces are removed:

```nasm
        two {eax}, {[rbx+8]}                  ; %2 = [rbx+8]
        ccallf cairo_arc, {r12}, {xmm0, qword [y], 5.0, 0.0, TWO_PI}
```

[[ccallf]] relies on this: its second and third parameters are brace-wrapped lists that it passes on to other macros.

## Special parameters

| Token | Meaning |
|---|---|
| `%0` | number of parameters (after defaults are applied) |
| `%00` | the label written in front of the macro call, if any |
| `%1` … `%9`, `%10`, `%{10}` | parameters |
| `%{2:-1}` | parameters 2 through the last, comma-separated |
| `%{a:b}` | parameters a to b; negative numbers count from the end (−1 = last); a > b gives them in reverse |
| `%+1` | parameter 1, which must be a condition code (`z`, `ae`…) |
| `%-1` | the **inverse** condition of parameter 1 (`z` → `nz`, `ae` → `nae`) |
| `%%name` | macro-local label or macro, unique per expansion |
| `%?`, `%??` | the macro name as called / as defined |

Checked with `nasm -E`, for `last 1, 2, 3, 4` and `last 1, 2, 3`:

```nasm
%macro last 1-*
  db %{2:-1}        ; 2,3,4
  db %{-1:1}        ; 4,3,2,1   (reversed)
  db %{-1:-1}       ; the last one
%endmacro
```

`%{-1}` alone is **not** "the last parameter": NASM reads `%-1` as the inverted condition code and fails with `` macro parameter `%-1' is not a condition code ``. Use `%{-1:-1}`.

nasmkit's [[sys]] and [[ccall]] pass "all but the first" this way:

```nasm
%macro sys 1-7.nolist
  %if %0 > 1
    __nk_load_sys %{2:-1}
  %endif
  mov eax, %1
  syscall
%endmacro
```

### `%00`: the label before the call

```nasm
%macro lbl 0
  %00: db 99
%endmacro
mylabel: lbl                ; nasm -E:  mylabel: db 99
```

### Condition-code parameters

```nasm
%macro jump_if_not 2
  j%-1 %2
%endmacro
        jump_if_not ae, done        ; jnae done
```

## Walking a parameter list with %rotate

`%rotate N` shifts the parameters left by N (the first ones move to the end); `%rotate -N` shifts right. Together with `%rep %0` it visits every argument. This is the heart of nasmkit's argument loading ([[How Macro Arguments Are Passed]]):

```nasm
%macro __nk_load_sys 0-6.nolist
  %rep %0
    __nk_push_arg %1          ; push %1 (a "string" becomes a pointer)
    %rotate 1
  %endrep
  %if %0 >= 6
    pop r9
  %endif
  ; ... down to
  %if %0 >= 1
    pop rdi
  %endif
%endmacro
```

NASM's own `global` is the same pattern: `%rep %0` / `[global %1]` / `%rotate 1`.

## Macro-local labels

`%%name` in a macro body becomes a unique `..@N.name` label in each expansion, so a macro used twice does not define the same label twice:

```nasm
%macro or_die 1+.nolist          ; io.inc
  cmp rax, -4095
  jb %%ok
  die %1
%%ok:
%endmacro
```

`nasm -E` shows the generated names, for example `..@8.skip`. Because they start with `..@`, they do not disturb the caller's local labels ([[Labels and Symbols#Local labels]]).

`%%` also works for macro-local single-line macros: `%assign %%i 0`, `%define %%dst %1` (used in [[ccall.inc]]).

## .nolist

Adding `.nolist` after the parameter count (`%macro sys 1-7.nolist`) hides the expansion from the listing file and, more importantly in nasmkit, makes debug line information point every generated instruction at the **calling** line. Stepping in gdb goes over a macro in one step. See [[Debug Info and .nolist Macros]].

Listing without and with `.nolist`:

```text
     7                                          zero_listed eax
     2 00000000 31C0                <1>  xor %1, %1
     8 00000002 31DB                            zero_quiet ebx
```

`-Lf` ignores `.nolist`; `-Lm` adds a line showing each call with its arguments (`;;; [macro] zero_listed {eax}`). See [[Listing Files and Preprocessor Output]].

## Overloading

Several macros may share a name if their parameter counts do not overlap. NASM picks by the number of arguments:

```nasm
%macro show 1.nolist
  print_udec %1
  print_nl
%endmacro
%macro show 2+.nolist
  print_lit %1, " = "
  show %2
%endmacro
```

Defining a macro again with the **same** count replaces it and warns: `` redefining multi-line macro `twice' [-w+pp-macro-redef-multi] ``.

## %unmacro, %exitmacro

- `%unmacro NAME COUNT` removes the definition that takes exactly that parameter spec: `%unmacro over 1`. (`%unimacro` for `%imacro`s.)
- `%exitmacro` stops the current expansion, usually inside an `%if`:

```nasm
%macro ex 1
  %if %1 == 0
    %exitmacro
  %endif
  db %1
%endmacro
```

## Recursion

- A `%macro` that calls itself is **not** expanded again: the inner call is left as text (`count 3 - 1`) and the assembler then rejects it.
- `%rmacro` is meant to allow recursion, but in NASM 3.01 every recursive `%rmacro` tested crashed NASM with a segmentation fault (even a three-level countdown). Use `%rep` with `%rotate` or `%assign` counters instead ([[Repetition]]).

## A complete example

```nasm
; mmacro.asm - parameters, defaults, %0, %rotate, %%labels, overloading
%include "io.inc"

; maxof DEST, v1 [, v2 ...] - DEST = largest of the unsigned values
%macro maxof 2-*.nolist
  %define %%dst %1           ; remember DEST before rotating
  mov %%dst, %2
  %rotate 2                  ; now %1 is v2
  %rep %0 - 2
    mov r11, %1
    cmp %%dst, r11
    cmovb %%dst, r11         ; take r11 if DEST < r11
    %rotate 1
  %endrep
%endmacro

; stars [COUNT] - print COUNT stars (default 3) and a newline
%macro stars 0-1.nolist 3
  mov r12, %1
%%again:                     ; macro-local: unique in every expansion
  print_lit "*"
  dec r12
  jnz %%again
  print_nl
%endmacro

; show VALUE / show LABEL_TEXT, VALUE - overloaded on parameter count
%macro show 1.nolist
  print_udec %1
  print_nl
%endmacro
%macro show 2+.nolist         ; 2+: everything after the first comma is %2
  print_lit %1, " = "
  show %2
%endmacro

section .text
global _start
_start:
        maxof rbx, 7, 42, 3, 19
        show rbx
        show "max", rbx
        stars
        stars 5
        sys_exit 0
```
```text
42
max = 42
***
*****
```

`nasm -E` of `maxof rbx, 7, 42, 3, 19`:

```nasm
 mov rbx, 7
 mov r11, 42
 cmp rbx, r11
 cmovb rbx, r11
 mov r11, 3
 cmp rbx, r11
 cmovb rbx, r11
 mov r11, 19
 cmp rbx, r11
 cmovb rbx, r11
```

[[CMOVcc]] does the conditional move. rbx and r12 are used because nasmkit's io macros preserve them ([[Clobbered Registers]]).

## %arg, %local, %stacksize

These old directives name `rbp`-relative stack slots. They need a context (`%push`) and are described in [[Context Stack#Stack frames with %arg and %local]].

## Writing good macros

- Add `.nolist` to macros that are finished and trusted.
- Use `%%` labels for every internal label.
- Document which registers the macro clobbers ([[Clobbered Registers]]).
- Check arguments with `%ifid`, `%ifnum`, `%ifstr`, `%ifidni` and stop with `%error` ([[Conditional Assembly]]).
- When a mistake would make the macro emit broken code, use `%fatal` instead of `%error`. `%error` messages are only printed in NASM's final pass; if the broken code makes pass 1 fail first, the user sees NASM's follow-on error (`operands differ by a non-scalar`) and never your message. nasmkit's [[proc.inc]] uses `%fatal` for this reason (see [[Conditional Assembly#Messages: %error, %warning, %fatal, %note]]).
- For a large, real example of argument parsing in the preprocessor (`%defstr`, `%substr`, `%deftok`, `%rotate`, contexts), read `include/proc.inc`: it parses conditions such as `rax u<= qword [limit]` as text.
- Read [[Recipe - Add a New Macro]] for nasmkit's conventions.

## See also
- [[proc.inc]]: a large set of macros built with these features
- [[Single-line Macros]]
- [[Conditional Assembly]]
- [[Repetition]]
- [[Context Stack]]
- [[How Macro Arguments Are Passed]]
- [[Listing Files and Preprocessor Output]]
