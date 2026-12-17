---
tags: [layer]
---
# opts.inc

Command-line options from a table: you list the options once, with their names, variables and help texts, and [[opts_parse]] reads the arguments, sets the variables, collects the operands, prints `-h` help and reports every mistake with a precise message. The hand-written loop of 60-100 lines that every program used to have becomes a table of one line per option.

```nasm
%include "opts.inc"
opts_begin options, "seek [options] TEXT [PATH...]", "Print the lines that contain TEXT."
  opt_flag   'i', "ignore-case", nocase, "ignore the case of ASCII letters"
  opt_number 'j', "jobs",        jobs, "N", "N threads"
opts_end
    ...
    args_init
    opts_parse options          ; rax = number of operands, rdx = them
```

## When to use it
Any program that takes options: it gives it GNU-style options (`-il`, `-j4`, `--jobs=4`, `--ign`, options after the file names, `--`) and a help text in the usual form, for less code than reading `argv` by hand. Programs with only operands get `-h` and the "unknown option" check for free (two lines: [[opts_begin]], [[opts_end]]). For the raw arguments, [[args.inc]] is still there.

## What it includes and needs
- Includes [[syscalls.inc]] and [[fmt.inc]] (so [[print]], [[eprint]], [[sprint]], [[quit]] and `proc` come with it). Call [[args_init]] ([[args.inc]]) first: the parser reads `nk_argv`.
- Runtime: `lib/opts.asm` in `libnasmkit.a`, system calls only (no libc; it works in `_start` and `main` programs). Not for threads: parse once, at the start.

## Macros
| Macro | Does |
|---|---|
| [[opts_begin]] `NAME, USAGE [, DESCRIPTION]` | start a table |
| [[opts_mode]] `MODE` | where options may stand: `OPTS_PERMUTE` (anywhere, default), `OPTS_IN_ORDER` (until the first operand), `OPTS_OPERANDS_FIRST` (find style); `+ OPTS_LONG_ONLY` for `-name` |
| [[opts_operands]] `MIN, MAX` | how many operands (`MAX` -1: no limit) |
| [[opts_version]] `TEXT` | a `--version` option |
| [[opts_epilog]] `TEXT` | text after the options in the help |
| [[opts_status]] `N` | exit status for usage mistakes (default 2) |
| [[opt_flag]] `S, L, VAR, HELP [, VALUE]` | no value: `VAR` = 1 (or `VALUE`) |
| [[opt_count]] `S, L, VAR, HELP` | no value: `VAR` + 1 each time (`-vvv`) |
| [[opt_number]] `S, L, VAR, META, HELP [, MIN, MAX]` | a decimal number, optionally within limits; negative too if `MIN` < 0 |
| [[opt_size]] `S, L, VAR, META, HELP` | a size in bytes: `4096`, `10k`, `2M`, `1G`, `1T` (`2m` = `2M`) |
| [[opt_string]] `S, L, VAR, META, HELP` | any text: `VAR` = its address |
| [[opt_list]] `S, L, COUNT, ARRAY, MAX, META, HELP` | repeatable: every value into an array |
| [[opt_choice]] `S, L, VAR, "a\|b\|c", HELP` | one of some words: `VAR` = its number |
| [[opt_call]] `S, L, FUNC, META, HELP` | your function checks the value (`META` 0: no value) |
| [[opt_optional]] `VALUE` | after an option: its value may be left out (`--color[=WHEN]`); alone it gets `VALUE` |
| [[opts_command]] `NAME, TABLE, HELP` | a subcommand (`prog run ...`) whose arguments are read with `TABLE` |
| [[opts_end]] | end the table |
| [[opts_parse]] `NAME` | read the arguments: `rax` = operand count, `rdx` = operand array, `rcx` = the table used (a command's) |
| [[opts_operand]] `I` | `rax` = operand `I`, or 0 |
| [[opts_fail]] `FMT [, args]` | a usage mistake of your own, in the same form; exits |
| [[opts_help]] `NAME` | print the help text |

`S` is the short name (`'v'`, or 0 for none), `L` the long name (`"verbose"`, or 0), `META` the value's name in the help (`"N"`, `"FILE"`). `-h`/`--help` and (with [[opts_version]]) `--version` are added by themselves. `OPTS_INT_MIN` and `OPTS_INT_MAX` (-2⁶³, 2⁶³-1) are the limits for a signed [[opt_number]] with no limit on one side.

## A complete program
`seq` with three options and one or two operands that must be numbers (checked with [[opts_fail]]):

```nasm
; nseq.asm - print a sequence of numbers, like seq
;   nseq [options] [FIRST] LAST
%include "args.inc"
%include "opts.inc"

opts_begin options, "nseq [options] [FIRST] LAST", "Print the numbers from FIRST (default 1) to LAST."
  opts_operands 1, 2
  opts_version "nseq 1.0"
  opt_number 'i', "increment", step,  "N", "count in steps of N (default 1)", 1, 1000000
  opt_string 's', "separator", sep,   "TEXT", "put TEXT between the numbers (default: a newline)"
  opt_flag   'w', "equal-width", width, "pad with zeros to the width of LAST"
opts_end

section .data
step:    dq 1
sep:     dq newline
newline: db 10, 0

section .bss
width:   resq 1
first:   resq 1
last:    resq 1

section .text
global _start

; number(text) -> rax = the operand as a number, or a usage mistake
proc number, text
    parse_udec qword [text]
    .if rdx == [text] || byte [rdx] != 0
        opts_fail "not a number: '%s'", qword [text]
    .endif
endproc

; digits(n) -> rax = how many decimal digits n has
proc digits, n
    mov rax, [n]
    mov ecx, 10
    xor r8d, r8d
    .repeat
        xor edx, edx
        div rcx
        inc r8
    .until rax == 0
    mov rax, r8
endproc

_start:
    args_init
    opts_parse options                  ; rax = 1 or 2 operands, rdx = them
    mov rbx, rdx
    mov qword [first], 1
    .if rax == 2
        invoke number, qword [rbx]
        mov [first], rax
        add rbx, 8
    .endif
    invoke number, qword [rbx]
    mov [last], rax
    ; the width of LAST, for -w
    xor r13d, r13d
    .if qword [width] != 0
        invoke digits, qword [last]
        mov r13, rax
    .endif
    mov r12, [first]
    .while r12 u<= qword [last]
        .if r12 != qword [first]
            print "%s", qword [sep]
        .endif
        invoke digits, r12
        mov rbx, rax                    ; (print changes rax)
        .while rbx u< r13               ; -w: zeros in front
            print "0"
            inc rbx
        .endw
        print "%u", r12
        add r12, [step]
    .endw
    print "\n"
    quit 0
```
```text
$ ./build/nseq 3
1
2
3
$ ./build/nseq -w 8 10
08
09
10
$ ./build/nseq 1 10 -i 3 -s ', '
1, 4, 7, 10
$ ./build/nseq -h
usage: nseq [options] [FIRST] LAST
Print the numbers from FIRST (default 1) to LAST.

Options:
  -i, --increment=N     count in steps of N (default 1)
  -s, --separator=TEXT  put TEXT between the numbers (default: a newline)
  -w, --equal-width     pad with zeros to the width of LAST
  -h, --help            show this help and exit
      --version         show the version and exit
$ ./build/nseq 1 x
nseq: not a number: 'x'
usage: nseq [options] [FIRST] LAST   (nseq -h: help)
$ ./build/nseq -i 0 5
nseq: option -i: '0' is out of range (1 to 1000000)
usage: nseq [options] [FIRST] LAST   (nseq -h: help)
$ ./build/nseq --incr=2 --equal 1 9
1
3
5
7
9
$ ./build/nseq
nseq: missing operand
usage: nseq [options] [FIRST] LAST   (nseq -h: help)
```

## How the arguments are read
- **Short options** are one letter after `-`, several can go together: `-qw` = `-q -w`. A value follows directly or as the next argument: `-i3`, `-i 3`.
- **Long options**: `--increment=3` or `--increment 3`. A long name may be shortened as long as only one option starts that way (`--incr`); otherwise: `option --ver is ambiguous: --verbose --version`.
- **Operands** (everything else) may come before, between and after options (`OPTS_PERMUTE`, as GNU tools do); [[opts_mode]] changes that. `--` ends the options: the rest are operands even if they start with `-`. A lone `-` is an operand (by custom: standard input).
- A value is taken from the next argument even if it starts with `-` (`-s -` sets the separator to `-`; `-o -5` gives a signed [[opt_number]] -5).
- **Optional values** ([[opt_optional]]) only attached: `--color=never`, `-cnever`; `--color` or `-c` alone takes the table's value, and the next argument is never the value.
- **Negative numbers:** `-5` standing alone is an option, as with GNU `getopt` (a short option `5`: `unknown option -5` unless the table has one); only as the value of an option is it a number. A negative operand goes after `--`.
- **Commands** ([[opts_command]]): in a table with commands, options are read until the first operand, which names the command; the arguments after it are read with the command's table (own options, operands, `-h`, mode). So global options go before the command: `prog -v run -x FILE`.
- The same option given twice: the last value wins ([[opt_list]]: all are kept; [[opt_count]]: counted).

## Messages
Mistakes go to stderr as one line saying what is wrong, then the usage line, and the program ends with status 2 ([[opts_status]] changes it), the way GNU tools do it:

```text
seek: option -j: 'x' is not a number
usage: seek [options] TEXT [PATH...]   (seek -h: help)
```

| Mistake | Message |
|---|---|
| unknown option | `unknown option -k`, `unknown option --frob` |
| shortened name fits several | `option --ver is ambiguous: --verbose --version` |
| no value | `option -j needs a value` |
| a value for a flag | `option --quiet takes no value` |
| [[opt_number]] | `option -j: 'x' is not a number`, `option -j: '0' is out of range (1 to 64)` |
| [[opt_size]] | `option -m: '5q' is not a size (like 4096, 10k, 2M, 1G)` |
| [[opt_choice]] | `option -k: 'x' is not one of: oldest, newest, shortest, first` |
| [[opt_list]] | `option -g given more than 16 times` |
| [[opt_call]] | `option -size: ` and the function's reason |
| [[opt_number]] signed | `option -o: '-200' is out of range (-100 to 100)`, `(at least -20)`, `(at most 10)` |
| [[opts_operands]] | `missing operand`, `extra operand 'c'` |
| [[opts_command]] | `missing command`, `unknown command 'x'` |
| `OPTS_OPERANDS_FIRST` | `'x' must come before the options` |

The program name is the first word of the usage line (not `argv[0]`, so messages do not depend on how the program was started). After a command, the usage line is the command table's and the hint names the command: `(prog run -h: help)`.

## Notes
- **The table is data.** It is built in `.data` by the macros at assembly time (the layout is `NkOpts` and `NkOpt` in the include file); nothing is allocated except one array for the operands. A short name used twice in a table, or an option outside a table, is an assembly error.
- **Defaults** are the variables' starting values: in `.data` for anything but 0.
- **Checks the table cannot express** (an operand must be a number, two options exclude each other) go after [[opts_parse]] with [[opts_fail]]; values that need a special syntax go to an [[opt_call]] function.
- Do not name variables like the macros (`opt_count:`): NASM warns, since `opt_count` is a macro with parameters.
- **Subcommands** are tables too: one per command, named in the top table with [[opts_command]] (`git commit -m X` style; nesting works: `prog remote add`). An option wanted both before and after the command goes in both tables, with the same variable.
- Not supported: options with several values at once (`--range 1 5`: use [[opt_list]] or one value with a separator), abbreviated command names.

## Programs that use it
- [[Application - seek]]: GNU style, a list option (`-g`), a number (`-j`).
- [[Application - dupes]]: many kinds in one table ([[opt_size]], [[opt_choice]] for `-k` and `--hash`, [[opt_list]] for `-K`, [[opt_flag]] with a value for `-z`), and checks with [[opts_fail]] for options that exclude each other.
- [[Application - ff]]: `find` style: `OPTS_OPERANDS_FIRST + OPTS_LONG_ONLY`, exit status 1, [[opt_choice]] for `-type`, [[opt_call]] for `-size`.
- [[Application - httpd]]: [[opt_number]] with ranges (`-p`, `-t`), [[opt_call]] to check an address (`-b`); the options win over its settings file.
- [[Application - nkdu]]: one optional operand, a long [[opts_epilog]], [[opt_list]] for `-e GLOB`.

## See also
- [[Recipe - Command-Line Options]]
- [[args.inc]], [[Recipe - Process Command-Line Arguments]]: the arguments by hand
- [[libnasmkit Routines#lib/opts.asm]]
