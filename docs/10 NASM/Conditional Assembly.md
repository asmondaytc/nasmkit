---
tags: [nasm, reference, preprocessor]
---
# Conditional Assembly

The preprocessor can include or skip lines depending on a condition: build options (`%ifdef DEBUG`), numeric tests (`%if LEVEL >= 2`), and tests on macro arguments (`%ifidni %1, rsp`, `%ifnum %2`). Skipped lines are never assembled, so they need not even be valid. This note lists every `%if` form in NASM 3.01, the function forms (`%isdef()`…), and the message directives `%error`, `%warning`, `%fatal`.

## Structure

```nasm
%if CONDITION
    ...
%elif CONDITION          ; any number of %elif
    ...
%else
    ...
%endif
```

- Every `%if` form has an `%elif` form (`%elifdef`, `%elifidni`…) and a negated form with `n` (`%ifndef`, `%elifnnum`).
- Conditions are evaluated by the **preprocessor**: they can use numbers, `%define`/`%assign` macros and macro parameters, but **not** labels or `equ` constants.
- `%else` after `%else` warns `` `%else' after `%else', ignoring content [-w+pp-else-else] ``; `%elif` after `%else` warns `` `%elif' after `%else', ignoring content [-w+pp-else-elif] ``.
- To comment out a block: `%if 0` … `%endif`.

## Every %if form

| Directive | True when | Example |
|---|---|---|
| `%if expr` | the numeric expression is non-zero | `%if LEVEL >= 2 && %0 > 1` |
| `%ifdef NAME` | a single-line macro NAME exists | `%ifdef DEBUG` |
| `%ifdefalias NAME` | NAME is a `%defalias` alias | `%ifdefalias __FILE__` |
| `%ifmacro NAME [count]` | a multi-line macro exists (with that parameter count or range) | `%ifmacro print_udec 1` |
| `%ifctx name` | the top of the context stack is `name` | `%ifctx if` (see [[Context Stack]]) |
| `%ifidn a, b` | the two token sequences are identical | `%ifidn %1, rax` |
| `%ifidni a, b` | identical ignoring case | `%ifidni %1, rsp` |
| `%ifid text` | the text starts with an identifier | `%ifid %1` |
| `%ifnum text` | the text starts with a number (a leading `-` is allowed) | `%ifnum %2` |
| `%ifstr text` | the text starts with a quoted string | `%ifstr %1` |
| `%iftoken text` | the text is exactly one token | `%iftoken %1` |
| `%ifempty text` | the text is empty | `%ifempty %2` |
| `%ifenv NAME` | an environment variable is set (name with or without quotes) | `%ifenv HOME` |
| `%iffile "path"` | the file exists | `%iffile "config.inc"` |
| `%ifdirective %name` | NAME is a preprocessor directive known to this NASM | `%ifdirective %defalias` |
| `%ifusable pkg` | a `%use` package of that name exists | `%ifusable smartalign` |
| `%ifusing pkg` | that package has been `%use`d | `%ifusing altreg` |
| `%ifdifi a, b` | exists in 3.01; see the note below | |

> [!important] `%ifid`, `%ifnum`, `%ifstr` look at the first token
> Tested with NASM 3.01: `%ifid rax junk` is true, `%ifid qword [x]` is true (first token `qword`), `%ifid [rbx]` is false, `%ifnum 5 abc` and `%ifnum 1+1` are true, `%ifnum -1` is true. Use `%iftoken` to require a single token. nasmkit's [[ccall.inc]] relies on this: `%ifid %1` is true for `qword [mem]` and false for a literal like `1.5`, which tells `ccallf` how to push a double argument.

`%ifdifi` is accepted but in tests `%ifdifi a, b` and `%ifdifi a, A` were **both** false; do not rely on it. Use `%ifnidni` for "different, ignoring case".

### Checks on registers in nasmkit

[[ccall.inc]] detects an xmm register argument with `%ifidni` in a loop:

```nasm
  %assign %%isxmm 0
  %assign %%i 0
  %rep 16
    %ifidni %1, xmm%[%%i]
      %assign %%isxmm 1
    %endif
    %assign %%i %%i + 1
  %endrep
```

and the macro layers use include guards:

```nasm
%ifndef NASMKIT_SYSCALLS_INC
%define NASMKIT_SYSCALLS_INC
...
%endif ; NASMKIT_SYSCALLS_INC
```

## Function forms

NASM 3 adds a function for every test. Each returns 1 or 0 and can be used inside any expression, which allows combining tests with `&&` and `||`:

```nasm
%if %isdef(DEBUG) && %isnum(%2)
```

Available: `%is`, `%isdef`, `%isndef`, `%isdefalias`, `%ismacro`, `%isctx`, `%isidn`, `%isidni`, `%isid`, `%isnum`, `%isstr`, `%istoken`, `%isempty`, `%isenv`, `%isfile`, `%isdirective`, `%isusable`, `%isusing`, `%isdifi`, and the `%isn…` negations of each.

Results checked with `nasm -E`:

| Call | Result |
|---|---|
| `%istoken(abc)` / `%istoken(abc def)` | 1 / 0 |
| `%isempty( )` | 1 |
| `%isidn(eax, EAX)` / `%isidni(eax, EAX)` | 0 / 1 |
| `%ismacro(mm)`, `%ismacro(mm 2)`, `%ismacro(mm 1-3)` for `%macro mm 2` | 1, 1, 1 |
| `%ismacro(mm 1)` | 0 |
| `%isdirective(%rep)` / `%isdirective(mov)` | 1 / 0 |
| `%isfile("/etc/hostname")`, `%isenv(HOME)` | 1, 1 |

`%ismacro` is for **multi-line** macros; `%ismacro(sq)` for a `%define sq(x)` is 0. Use `%isdef` for single-line macros.

### %cond() and %sel()

```nasm
db %cond(1, "yes", "no")       ; "yes"
db %cond(0, "yes", "no")       ; "no"
db %sel(2, "x", "y", "z")      ; "y"   (1-based)
```

`%cond(expr, a, b)` picks a or b; `%sel(n, ...)` picks the n-th argument. Both are expression-time `?:` for the preprocessor. See [[Preprocessor String Functions]].

## Messages: %error, %warning, %fatal, %note

| Directive | Effect |
|---|---|
| `%warning text` | prints `file:line: warning: text [-w+user]` and continues |
| `%error text` | prints `file:line: error: text`; assembly continues to find more errors, then fails |
| `%fatal text` | prints `file:line: fatal: text` and stops at once |
| `%note text` | accepted, but printed nothing in tests (even with `--info`) |

The text is macro-expanded first, so `%warning value is N` shows N's value. Quotes around the text are removed: `%error "set_flag: rsp is not allowed"` prints `error: set_flag: rsp is not allowed`.

> [!note] `%warning` appears only in the final pass
> When assembling (not with `-E`), user warnings are printed in the last pass. A `%fatal` stops NASM before that pass, so warnings from earlier lines may never appear. Use `%error` when you want to see everything.

> [!warning] `%error` can be hidden too
> Like warnings, `%error` messages are collected and printed in the final pass. If the macro that raised the error goes on to emit code that NASM cannot assemble, assembly can stop in pass 1 with that follow-on error, and your `%error` text is never shown. For example, a macro that reports "put spaces around the operator" with `%error` but still emits `cmp rax>5, 0` shows only `` `>': operands differ by a non-scalar ``. Use `%fatal`, or make sure no broken code is emitted after `%error`. nasmkit's [[proc.inc]] uses `%fatal` for its structural errors.

`-w-user` hides `%warning` output; `-Werror=user` turns it into errors. See [[NASM Warnings]].

## A complete example

```nasm
; cond.asm - conditional assembly: build options and argument checks
%include "io.inc"

%define DEBUG                  ; comment out for a quiet build
%define LEVEL 2

; trace "text" - print only in DEBUG builds
%macro trace 1+.nolist
  %ifdef DEBUG
    eprint_lit "[trace] ", %1, 10
  %endif
%endmacro

; set_flag REG, VALUE - VALUE must be 0 or 1, REG must not be rsp
%macro set_flag 2.nolist
  %ifidni %1, rsp
    %error "set_flag: rsp is not allowed"
  %elifnnum %2
    %error "set_flag: VALUE must be a number"
  %elif %2 != 0 && %2 != 1
    %error "set_flag: VALUE must be 0 or 1"
  %else
    mov %1, %2
  %endif
%endmacro

section .text
global _start
_start:
        trace "starting"
        set_flag rbx, 1
%if LEVEL >= 2
        print_lit "level 2 features on", 10
%elif LEVEL == 1
        print_lit "level 1", 10
%else
        print_lit "minimal", 10
%endif
        print_udec rbx
        print_nl
        trace "done"
        sys_exit 0
```
```text
[trace] starting
level 2 features on
1
[trace] done
```

(The `[trace]` lines go to stderr through [[eprint_lit]].) Changing the call to `set_flag rbx, 2`:

```text
cond_bad.asm:31: error: set_flag: VALUE must be 0 or 1
```

To choose options from the command line instead, leave out the `%define` and run `nasm -DDEBUG -DLEVEL=1 ...` ([[NASM Command Line]]). nkbuild does not pass `-D` options; define them in the source or in an included file.

## Pitfalls

- **Labels in `%if`**: `%if msg_len > 10` does not work; `msg_len` is an assembler symbol. Compute it with `%strlen` on the string instead, or check at run time.
- **`%ifdef` on an `equ`**: only `%define`/`%assign` names count.
- **Empty macros**: `%define DEBUG` (empty) is defined, so `%ifdef DEBUG` is true, but `%if DEBUG` fails with `error: expression syntax error` because the expression is empty. Use `%define DEBUG 1` if you want both.
- **Case**: `%ifidn` is case-sensitive; compare registers with `%ifidni` (`RSP` and `rsp` are the same register).

## See also
- [[Single-line Macros]]
- [[Multi-line Macros]]
- [[Repetition]]
- [[Preprocessor String Functions]]
- [[Context Stack]]
- [[Standard Macros and Predefined Symbols]]
