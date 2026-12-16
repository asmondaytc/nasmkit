---
tags: [reference, tools]
aliases: [nkfmt: off, nkfmt: on]
---
# nkfmt

`tools/nkfmt` lines up NASM source in columns, the way the kit's own sources look: labels at column 0, instructions indented by 4, each `.if`/`.while`/`.repeat` body 4 more, trailing comments in one column. It changes only the white space *between* the parts of a line, never what NASM assembles, and never adds or removes a line. In Lite XL, Ctrl+Alt+A runs it on the file or the selected lines ([[Lite XL - Formatting and Snippets]]).

A file written in a hurry:

```nasm
%include "proc.inc"

section .data
greeting: db "hello", 10
greeting_len equ $ - greeting
count: dq 0  ; how many times

section .text
global _start

; shout(n) - print the greeting n times
proc shout, n
uses rbx
mov rbx,[n]
.while rbx != 0   ; n times
print_lit "hello", 10
dec rbx
.endw
endproc

_start:
invoke shout, 3
quit 0
```

`nkfmt demo.asm` prints:

```nasm
%include "proc.inc"

section .data
greeting:    db "hello", 10
greeting_len equ $ - greeting
count:       dq 0                       ; how many times

section .text
global _start

; shout(n) - print the greeting n times
proc shout, n
    uses rbx
    mov rbx,[n]
    .while rbx != 0                     ; n times
        print_lit "hello", 10
        dec rbx
    .endw
endproc

_start:
    invoke shout, 3
    quit 0
```

(`mov rbx,[n]` keeps its missing space: operands are never touched, see below.)

## Usage

```sh
nkfmt FILE...                 # print each FILE formatted (FILE "-": standard input)
nkfmt -i FILE...              # format the files in place
nkfmt --check FILE...         # change nothing; exit 1 and name each file that would change
```

```text
$ nkfmt --check demo.asm
demo.asm: not formatted
$ echo $?
1
```

| Option | Default | Meaning |
|---|---|---|
| `-i`, `--in-place` | | write the result back into each file (a file that is already formatted is not written) |
| `--check` | | exit status 1 if any file would change (for a Makefile or a commit hook) |
| `--comment-column N` | 40 | trailing comments start after N characters; code longer than that gets its comment one space after it |
| `--indent N` | 4 | spaces per level |
| `--operand-column N` | 0 | operands start N characters after the start of the mnemonic (`mov     rax, 1` with 8); 0 means one space after the mnemonic |
| `--no-align-data` | | do not line up runs of data lines |

Exit status: 0 done, 1 `--check` found a file to change, 2 a bad option or a file that cannot be read.

## What goes where

| Line | Where it goes |
|---|---|
| `name:` and `.local:` labels | column 0, the instruction on the same line (if any) at the indent |
| `proc`/`endproc`, `cfunc`/`cret`, `testcase`/`endtest`, `section`, `global`, `extern`, `default`, `struc`/`endstruc`, `opts_begin`/`opts_end`, `__SECT__` | column 0 |
| instructions and macros | 4 spaces, plus 4 for each `.if`, `.while`, `.repeat` they are in (`.else`/`.elseif` one level out) |
| `%if`/`%rep` inside a proc | indented like instructions, their body one level more |
| fields between `struc` and `endstruc`, the lines of an `opts_begin` table | 2 spaces; a table's `opt_...` names padded to one width so the arguments start in one column |
| a run of data lines (`name: db ...`, `NAME equ ...`, `resq`, `times` ...) | the directives lined up after the longest label of the run (labels over 24 characters do not count); a `db` line without a label in the run joins that column (strings over several lines) |
| a trailing comment | after 40 characters (`--comment-column`), or one space after longer code |
| a comment-only line right under a trailing comment, starting in the same column | stays under that comment |
| other comment-only lines | column 0 if they were at column 0, else at the indent of the code around them |
| a word at column 0 outside `.text` (`cstr`, `align` in `.data` ...) | stays at column 0 |

## What it leaves alone

- **Operands**: everything after the mnemonic is kept exactly as written, even the spaces after commas, because macros such as [[.if]] read their arguments as text.
- `%macro` ... `%endmacro` bodies, `istruc` ... `iend`, preprocessor lines outside procs (`%define`, `%include` ...).
- A line ending in `\` and the line it continues onto.
- Anything between the two comment lines

```nasm
; nkfmt: off
mytable:  dq  1,   2,   3          ; my own columns
          dq 10,  20,  30
; nkfmt: on
```

- Strings: a `;` inside `"..."`, `'...'` or `` `...` `` is not a comment.
- Line ends (a CRLF file stays CRLF) and a last line without a newline. Trailing spaces are removed everywhere else.

## It never changes the program

`make test` formats every `.asm` and `.inc` file of the kit (about 290 files: the library, apps, examples, course, tests, templates) into a scratch copy, assembles each program before and after (`nasm -f elf64`), and compares the objects: all of them are identical to the byte. It also checks that formatting a formatted file changes nothing. The kit's own sources are not formatted with it: they predate it and use comment columns of their own.

## See also
- [[Lite XL - Formatting and Snippets]] (Ctrl+Alt+A)
- [[nklint]], [[Building with nkbuild]]
