---
tags: [nasm, reference]
---
# Labels and Symbols

A **symbol** is a name with a value. A **label** is a symbol whose value is an address: the position of the line it is on. NASM has ordinary labels, local labels that belong to the last ordinary label, macro-safe `..@` labels, constants defined with `equ`, and the two position symbols `$` and `$$`.

## Kinds of symbol at a glance

| Form | Example | Scope | Value |
|---|---|---|---|
| ordinary label | `count:` | whole file (and other files if `global`) | address of the line |
| local label | `.loop:` | belongs to the previous ordinary label | address; full name `count.loop` |
| `..@` label | `..@done:` | whole file, does not start a new local scope | address |
| constant | `LEN equ 16` | whole file | any constant expression |
| macro-local | `%%skip:` | one macro expansion | address; NASM names it `..@N.skip` |
| context-local | `%$end:` | one context of the context stack | address; see [[Context Stack]] |
| position | `$`, `$$` | — | start of current line, start of current section |

`%define` names are **not** symbols: they are text substitutions done by the preprocessor, before the assembler sees anything. See [[Single-line Macros]].

## Ordinary labels

```nasm
count_to_3:
        xor eax, eax
```

- The value is the offset of the line in its section. The linker turns it into an address.
- The name stays private to the object file unless you write `global count_to_3` (see [[Sections and Directives#Symbol directives]]).
- A label can be on its own line or in front of an instruction or data on the same line. Write the colon: a bare word on a line triggers the `label-orphan` warning (see [[NASM Syntax Basics#Labels without a colon]]).
- Labels are case-sensitive.
- Defining the same label twice with a different value is an error:

```text
w.asm:2: error: label `foo' inconsistently redefined
w.asm:1: info: label `foo' originally defined here
```

Defining it twice with the **same** value is allowed. With `-w+label-redef` (off by default) NASM reports it:

```text
r5.asm:2: warning: info: label `x' redefined to an identical value [-w+label-redef]
```

## Local labels

A label that starts with a single `.` is **local**: NASM glues it to the most recent ordinary label. Two functions can both have a `.loop`:

```nasm
; labels.asm - global, local and ..@ labels
%include "io.inc"

section .text
global _start
_start:
        call    count_to_3
        print_udec rax             ; 3
        print_nl
        call    other
        print_udec rax             ; 3 again
        print_nl
        sys_exit 0

count_to_3:                        ; ordinary label: starts a new scope
        xor     eax, eax
.loop:                             ; local label: really count_to_3.loop
        inc     eax
        cmp     eax, 3
        jb      .loop
        jmp     ..@done            ; ..@ label: does NOT start a new scope
..@done:
        jmp     .out               ; still count_to_3.out
.out:
        ret

other:
        xor     eax, eax
.loop:                             ; other.loop: no clash with count_to_3.loop
        inc     eax
        cmp     eax, 3
        jb      .loop
        ret
```
```text
3
3
```

The symbol table (`nm build/labels.o`) shows the real names:

```text
000000000000004e t count_to_3
0000000000000050 t count_to_3.loop
000000000000005b t count_to_3.out
0000000000000059 t ..@done
000000000000005c t other
000000000000005e t other.loop
0000000000000000 T _start
0000000000000000 r ..@9.s
0000000000000001 a ..@9.len
```

(The `..@9.s` / `..@9.len` symbols come from the `%%s` and `%%len` macro-local labels inside [[print_nl]]; see [[#Macro-local labels]].)

Rules:

- **Refer from outside** with the full name: `jmp count_to_3.loop`.
- **Any ordinary label resets the scope.** If you put an ordinary label in the middle of a function, the `.loop` after it belongs to the new label and a `jb .loop` written before it no longer finds its target. A data label written after a section switch in the middle of code counts too.
- **`equ` and `..@` names do not reset the scope.** [[cstr]] relies on this: it lays down its data under a `%%s` (`..@N.s`) label and then defines your name with `equ`, so a `cstr` can sit between `.loop:` and `jb .loop`. See [[Sections and Data#cstr in the middle of code and local labels]].
- A local label before any ordinary label is kept as is: `.loc` at the top of a file becomes the symbol `.loc`.
- Local labels appear in the object file's symbol table (lower-case `t` in `nm`), which is why gdb and edb can show `count_to_3.loop`. See [[Debugging with edb and gdb]].

## `..@` labels

A label starting with `..@` is a normal file-wide label that does **not** start a new local scope. Use it inside macros, or anywhere you need a label in the middle of a function without breaking the function's `.local` labels.

NASM itself uses `..@` names for macro-local labels: `%%skip` in the 17th macro expansion becomes `..@17.skip`.

## Macro-local labels

Inside a multi-line macro, `%%name` gives a label that is unique to each expansion. Use one wherever a macro needs an internal jump target or data label, or a second use of the macro will redefine the label:

```nasm
%macro or_die 1+.nolist      ; from io.inc
  cmp rax, -4095
  jb %%ok
  die %1
%%ok:
%endmacro
```

See [[Multi-line Macros#Macro-local labels]].

## Constants with equ

```nasm
msg:     db "hello", 10
msg_len  equ $ - msg            ; 6
BUFSZ    equ 4096
```

- `equ` gives the label on the same line a constant value instead of an address. The value is fixed once: `equ` cannot be redefined to a different value (same "inconsistently redefined" error).
- The colon is optional: `a: equ 5` and `a equ 5` are the same.
- The expression may refer to labels defined later; NASM resolves it during its passes:

```nasm
b equ c+1
c equ 2
        mov eax, b      ; B803000000  -> mov eax, 3
```

- An `equ` of a plain number is an **absolute** symbol (`nm` shows `A`). Making one `global` exports the number.
- An `equ` involving a label (like `$ - msg`, a difference of two addresses in the same section) is still a plain number. `here equ $` is an address.

Use `equ` for values that belong to the program (sizes, offsets); `%define` or `%assign` for things the preprocessor must see, such as values used in `%if` or `%rep`. `%if` cannot see `equ` values. See [[Conditional Assembly]].

## Current position

| Symbol | Means |
|---|---|
| `$` | the address of the **start of the current line** (or of the current `times` repetition) |
| `$$` | the address of the start of the current section |

```nasm
here:   dq $, $$, $-$$
```
```text
    17 0000001E [1E00000000000000]-     here:   dq $, $$, $-$$
    17 00000026 [0000000000000000]-
    17 0000002E 1E00000000000000
```

All three values were computed at the line start (`1E`), even though the third quadword sits at offset `2E`. `$-$$` is a plain number (the offset into the section); `$` and `$$` alone are addresses, shown in brackets because they need a relocation.

Common uses:

```nasm
msg:      db "hello", 10
msg_len   equ $ - msg                     ; length of the data above
          times 510-($-$$) db 0           ; pad a section to a size
          jmp $                           ; jump to itself: an infinite loop
```

`$` alone also prefixes identifiers (`$word`), see [[NASM Syntax Basics#Reserved words as names]]; `$` followed by a hex digit is an old hex-number syntax ([[Numbers Characters and Strings]]).

## Special symbols starting with `..`

| Symbol | Meaning | Where |
|---|---|---|
| `..@name` | non-scope label | all formats |
| `..start` | program entry point | **only** `-f obj` (DOS/OS2). In ELF64: `` error: unrecognised special symbol `..start' ``. Use `_start` or `main` (see [[Program Entry - _start vs main]]) |
| `..plt`, `..got`, `..gotpcrel`, `..gotoff`, `..gottpoff`, `..tlsie`, `..sym` | relocation types used with `wrt` | ELF; see [[Output Format ELF64#Position-independent code]] |

## Symbol types and sizes in ELF

In ELF output a global symbol can carry a type and a size, which debuggers and `nm`/`readelf` show:

```nasm
global add2:function
global table:data (table_end - table)
```

See [[Output Format ELF64#Symbol types, sizes and visibility]].

## Forward references

You may use a label before it is defined (`jmp later`). NASM runs as many passes as needed (`-Ox`, the default) to pick the shortest encodings. Two places do not accept forward references, because the value is needed immediately:

- `times` counts and `resb` sizes: `non-constant argument supplied to TIMES`
- preprocessor conditions: `%if` and `%rep` are evaluated before any label exists

## See also
- [[NASM Syntax Basics]]
- [[Expressions and Operators]]
- [[Sections and Directives]]
- [[Multi-line Macros]]
- [[Context Stack]]
- [[Output Format ELF64]]
