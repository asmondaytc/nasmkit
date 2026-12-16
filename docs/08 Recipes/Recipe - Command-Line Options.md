---
tags: [recipe, layer/opts]
---
# Recipe - Command-Line Options

**Goal:** give a program options the way Unix tools have them (`-u`, `-w 16`, `--align=center`, `-h`), with good messages for mistakes, without writing the argument loop yourself.

With [[opts.inc]] the options are a table; [[opts_parse]] does the reading. The steps:

1. **List the options** between [[opts_begin]] and [[opts_end]], one line each: short name, long name, the variable, and for options with a value its name in the help. Pick the kind by what the value is: [[opt_flag]] (none), [[opt_count]] (none, counted), [[opt_number]], [[opt_size]], [[opt_string]], [[opt_list]] (repeatable), [[opt_choice]] (one of some words), [[opt_call]] (your own check).
2. **Give the defaults** as the variables' starting values in `.data`.
3. **Say how many operands** the program takes with [[opts_operands]].
4. **Call [[opts_parse]]** after [[args_init]]. Afterwards the variables are set, `rax` is the number of operands and `rdx` points at them.
5. **Check the rest** (things only the program can know) with [[opts_fail]], before doing anything, so a mistake does not leave half an output.

## A complete program
A frame around some words, with a number, a choice, a value checked by a function and a flag:

```nasm
; banner.asm - print words in a frame
;   banner [options] WORD...
%include "args.inc"
%include "opts.inc"
%include "str.inc"

opts_begin options, "banner [options] WORD...", "Print the WORDs in a frame, one per line."
  opts_operands 1, -1
  opts_epilog "Example: banner -a right -c '#' hello world"
  opt_number 'w', "width",  width, "N", "the frame is N characters wide (default 20)", 5, 200
  opt_choice 'a', "align",  placing, "left|center|right", "where the words go in the frame"
  opt_call   'c', "char",   set_char, "C", "draw the frame with the character C (default *)"
  opt_flag   'u', "upper",  upper, "in capital letters"
opts_end

ALIGN_LEFT   equ 0
ALIGN_CENTER equ 1
ALIGN_RIGHT  equ 2

section .data
width:  dq 20
placing: dq ALIGN_LEFT
char:   dq '*'
not_one: db "give exactly one character", 0

section .bss
upper:  resq 1

section .text
global _start

; set_char(text) -> rax = 0, or why it cannot be the frame character
proc set_char, text
    mov rax, [text]
    .if byte [rax] == 0 || byte [rax + 1] != 0
        return not_one
    .endif
    movzx eax, byte [rax]
    mov [char], rax
    return 0
endproc

; repeat_char(c, n) - print c n times
proc repeat_char, c, n
    .while qword [n] > 0
        print "%c", qword [c]
        dec qword [n]
    .endw
endproc

; line(text) - one line of the frame: char, spaces, the word, spaces, char
proc line, text
    uses rbx, r12
    strlen qword [text]
    mov rbx, [width]
    sub rbx, 4                          ; room inside "* " and " *"
    sub rbx, rax                        ; spaces to share out
    xor r12d, r12d                      ; spaces in front
    .if qword [placing] == ALIGN_CENTER
        mov r12, rbx
        shr r12, 1
    .elseif qword [placing] == ALIGN_RIGHT
        mov r12, rbx
    .endif
    sub rbx, r12                        ; spaces after
    print "%c ", qword [char]
    invoke repeat_char, ' ', r12
    print "%s", qword [text]
    invoke repeat_char, ' ', rbx
    print " %c\n", qword [char]
endproc

_start:
    args_init
    opts_parse options
    mov r12, rdx                        ; the words
    mov rbx, rdx                        ; check them all before printing
    .while qword [rbx] != 0
        strlen qword [rbx]
        add rax, 4                      ; "* " and " *"
        .if rax > qword [width]
            opts_fail "'%s' does not fit into a frame %d wide", qword [rbx], qword [width]
        .endif
        add rbx, 8
    .endw
    invoke repeat_char, qword [char], qword [width]
    print "\n"
    .while qword [r12] != 0
        .if qword [upper] != 0
            str_upper qword [r12]
        .endif
        invoke line, qword [r12]
        add r12, 8
    .endw
    invoke repeat_char, qword [char], qword [width]
    print "\n"
    quit 0
```
```text
$ ./build/banner hello world
********************
* hello            *
* world            *
********************
$ ./build/banner -u -a center --width=16 -c= nasm kit
================
=     NASM     =
=     KIT      =
================
$ ./build/banner -h
usage: banner [options] WORD...
Print the WORDs in a frame, one per line.

Options:
  -w, --width=N  the frame is N characters wide (default 20)
  -a, --align=left|center|right
                 where the words go in the frame
  -c, --char=C   draw the frame with the character C (default *)
  -u, --upper    in capital letters
  -h, --help     show this help and exit

Example: banner -a right -c '#' hello world
$ ./build/banner -c ab hi
banner: option -c: give exactly one character
usage: banner [options] WORD...   (banner -h: help)
$ ./build/banner -w 8 toolong
banner: 'toolong' does not fit into a frame 8 wide
usage: banner [options] WORD...   (banner -h: help)
$ ./build/banner -a middle hi
banner: option -a: 'middle' is not one of: left, center, right
usage: banner [options] WORD...   (banner -h: help)
```

What the table gave for free: `-uac` style grouping, `--width=16` and `--width 16`, `--wid` for `--width`, the words before, between or after the options, `--` for a word that starts with `-`, `-h`, and the messages.

## Patterns
**A mode chosen by several flags.** Give each flag the same variable and its own value with [[opt_flag]]'s fifth argument; the last one given wins:
```nasm
  opt_flag 'd', "delete", mode, "delete the copies", MODE_DELETE
  opt_flag 'L', "link",   mode, "hard-link the copies", MODE_LINK
```

**A word that stands for a number.** [[opt_choice]] gives the word's index; a table of your own turns it into anything ([[Application - ff]] maps `-type f|d|l|...` to `DT_REG`, `DT_DIR`, `DT_LNK` this way):
```nasm
  opt_choice 0, "type", want_type, "f|d|l|p|s|c|b", "the kind of file"
  ...
types: db DT_REG, DT_DIR, DT_LNK, DT_FIFO, DT_SOCK, DT_CHR, DT_BLK
  ...
    mov rax, [want_type]
    movzx eax, byte [types + rax]
```

**An option that turns something off.** Start the variable at 1 and give the flag the value 0: `opt_flag 0, "no-color", color, "no colors", 0`.

**Programs that run another command** (`nice`, `xargs`, `env`): [[opts_mode]] `OPTS_IN_ORDER`, so the options end at the command's name and its own options are left alone.

**`find`-style options** (`ff DIR... -name GLOB -maxdepth 2`): [[opts_mode]] `OPTS_OPERANDS_FIRST + OPTS_LONG_ONLY` and, as `find` does, [[opts_status]] 1.

**Help without arguments.** If `rax` is 0 after [[opts_parse]], call [[opts_help]] and [[quit]].

**A value that may be left out** (`--color[=WHEN]`, `ls` style): [[opt_optional]] after the option gives the value it gets when it comes alone. Three cases, three places: not given = the variable's start value, alone = the `opt_optional` value, `--color=never` = what was typed:
```nasm
  opt_choice 'c', "color", color, "never|always|auto", "colour the output (alone: always)"
  opt_optional "always"
  ...
color: dq 2                     ; in .data: auto when -c is not given
```

**Negative numbers.** A negative `MIN` in [[opt_number]] makes it signed: `opt_number 'o', "offset", off, "N", "lines to move", -1000, 1000` takes `-o -5`, `-o-5`, `--offset=-5`. A lone `-5` stays an (unknown) option, as with GNU tools; a negative operand goes after `--`.

**Subcommands** (`git commit -m X`, `nk run`): one table per command, and [[opts_command]] lines in the top table. Global options go before the command, the command's after it; `rcx` after [[opts_parse]] says which table was used:
```nasm
opts_begin options, "todo [options] COMMAND [ARGS...]", "Keep a list of things to do."
  opt_flag 'q', "quiet", quiet, "say nothing when it works"
  opts_command "add",  add_opts,  "add TEXT to the list"
  opts_command "list", list_opts, "show the list"
opts_end
opts_begin add_opts, "todo add [options] TEXT", "Add TEXT to the list."
  opts_operands 1, 1
  opt_number 'p', "priority", prio, "N", "-10 to 10", -10, 10
opts_end
  ...
    opts_parse options
    .if rcx == add_opts
        ...
```
`todo -h` lists the commands, `todo add -h` shows the options of `add`, and a mistake after the command shows `add`'s usage line. For many commands, dispatch on the number instead: `mov rax, [options + NkOpts.command]` and a jump table.

## From hand-written parsing
A loop over [[arg]] with [[str_eq]] for each option, [[parse_udec]] for the numbers and a usage label becomes the table. Typical savings: [[Application - seek]] went from 780 to 688 lines, [[Application - ff]] from 346 to 238, the `main.asm` of [[Application - dupes]] from 469 to 266, and all three gained long options, options anywhere, precise messages and a complete `-h`. Keep the program's names and exit statuses: users' scripts depend on them.

## See also
- [[opts.inc]], [[opts_parse]]
- [[Recipe - Process Command-Line Arguments]]: the arguments by hand, with [[args.inc]]
