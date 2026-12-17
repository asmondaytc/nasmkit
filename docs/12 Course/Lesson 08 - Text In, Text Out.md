---
tags: [course, lesson]
---
# Lesson 08 - Text In, Text Out

**Goal:** print exactly the text you want, build text in memory, read numbers and words from the command line and from input, and turn all that into a small calculator.

**You need:** [[Lesson 07 - Files and Errors]] (reading lines), [[Lesson 05 - Arrays and Strings]] (strings in memory).

The programs are in `course/08-text-in-text-out/`.

## 1. print: format strings

[[print]] works like C's `printf`: a format string with `%` conversions, then one argument per conversion. Every argument is one 64-bit value: a register, a number, a label (an address), or `qword [memory]`.

```nasm
; formats.asm - lesson 8: what print can do

%include "fmt.inc"

section .data
pi:     dq 3.14159265358979

section .text
global _start

_start:
    mov rbx, 255
    print "decimal %d, unsigned %u, hex %x, HEX %X, octal %o, binary %b\n", rbx, rbx, rbx, rbx, rbx, rbx
    print "negative: %d   as unsigned: %u\n", -5, -5
    print "a character: %c, a string: %s\n", 'A', "hello"
    print "widths: [%5d] [%-5d] [%05d] [%+d]\n", 42, 42, 42, 42
    print "strings: [%10s] [%-10s] [%.3s]\n", "right", "left", "truncated"
    print "a double: %f  %.2f  %e\n", qword [pi], qword [pi], qword [pi]
    print "100%% sure, and \\n starts a new line\n"
    sys_exit 0
```

```text
decimal 255, unsigned 255, hex ff, HEX FF, octal 377, binary 11111111
negative: -5   as unsigned: 18446744073709551611
a character: A, a string: hello
widths: [   42] [42   ] [00042] [+42]
strings: [     right] [left      ] [tru]
a double: 3.141593  3.14  3.141593e+00
100% sure, and \n starts a new line
```

The ones you will use most:

| Conversion | Prints |
|---|---|
| `%d` / `%u` | signed / unsigned decimal |
| `%x` `%X` `%o` `%b` | hex, octal, binary |
| `%c` | one character |
| `%s` | a string that ends with a 0 byte |
| `%S` | a string given as **pointer, length** (two arguments) |
| `%f` `%e` | a double (its 64-bit pattern) |
| `%5d` `%-8s` `%05d` `%.2f` | width, left-align, zero-pad, precision |

`-5` printed with `%u` shows how the same 64 bits read as unsigned ([[Lesson 03 - Arithmetic and Flags]]). `\n` in the format becomes a newline even in "double quotes" because `print` handles escapes itself; `\\n` gives a real backslash.

## 2. sprint: text in memory, then line it up

[[sprint]] formats into a buffer instead of the screen. That lets you build a piece of text and then use it as one string, for example to right-align a price that has a decimal point (`%8s` pads the whole thing):

```nasm
; table.asm - lesson 8: building text in memory with sprint, then lining
; it up. Prices are kept in cents (integers) and shown as euros.

%include "proc.inc"
%include "fmt.inc"

section .data
names:  dq apple, bread, coffee
cents:  dq 45, 249, 1099
count   equ 3
apple:  db "apple", 0
bread:  db "bread (large)", 0
coffee: db "coffee", 0

section .bss
money:  resb 32

section .text
global _start

; euros(cents) -> money = "12.34"
proc euros, c
    mov rax, [c]
    xor edx, edx
    mov ecx, 100
    div rcx                     ; rax = euros, rdx = cents
    sprint money, 32, "%d.%02d", rax, rdx
endproc

_start:
    print "%-15s %8s\n", "item", "price"
    print "%-15s %8s\n", "---------------", "--------"
    xor ebx, ebx
    xor r12d, r12d              ; total
    .while rbx < count
        mov rax, [cents + rbx*8]
        add r12, rax
        invoke euros, rax
        print "%-15s %8s\n", qword [names + rbx*8], money
        inc rbx
    .endw
    invoke euros, r12
    print "%-15s %8s\n", "total", money
    sys_exit 0
```

```text
item               price
--------------- --------
apple               0.45
bread (large)       2.49
coffee             10.99
total              13.93
```

Money is kept as whole cents, so nothing is lost to rounding: `div` by 100 gives euros in `rax` and cents in `rdx`, and `%02d` puts the leading zero in `0.45`. File sizes have a ready-made formatter: [[fmt_size]] writes `4.5 KiB` or `1.2 MiB` into a buffer.

## 3. The command line

[[args_init]] must be the first line of `_start`: it records where Linux left the arguments (before anything is pushed). Then [[arg]] `I` gives argument I, or 0 when there are fewer; [[env_get]] looks up an environment variable (`args.args`: `hello 42 two-words -x`).

```nasm
; args.asm - lesson 8: the command line

%include "proc.inc"
%include "fmt.inc"
%include "args.inc"

section .text
global _start

_start:
    args_init                   ; first thing: records argc, argv, environment
    print "%d arguments (counting the program itself)\n", qword [nk_argc]
    print "  arg 0 is the program's own path\n"
    mov rbx, 1
    .while rbx u< [nk_argc]
        arg rbx                 ; rax = argv[rbx]
        print "  arg %d: [%s]\n", rbx, rax
        inc rbx
    .endw
    env_get "NO_SUCH_VARIABLE_HERE"
    print "an unset variable gives %d\n", rax
    sys_exit 0
```

```text
5 arguments (counting the program itself)
  arg 0 is the program's own path
  arg 1: [hello]
  arg 2: [42]
  arg 3: [two-words]
  arg 4: [-x]
an unset variable gives 0
```

Argument 0 is the program's own path. The shell splits the command line at spaces before your program sees it, so `two-words` is one argument but `two words` would be two. Options such as `-v` or `--width=N` are better left to [[opts.inc]], which reads them from a table and writes the `--help` text.

## 4. Reading numbers from input

Input arrives as lines. A line splits into words with [[next_token]], and a word becomes a number with [[parse_sdec]], which returns the value in `rax` and, in `rdx`, where it **stopped**. If it stopped at the end of the word, the whole word was a number:

```nasm
; sum_stdin.asm - lesson 8: read lines, split them into words, parse numbers
; Adds up every number on standard input; anything else is reported.

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size
line:   resb 256
cursor: resq 1

section .text
global _start

_start:
    reader_init rd, STDIN
    xor r12d, r12d              ; sum
    xor r13d, r13d              ; line number
    .while 1
        read_line rd            ; rax = line (not NUL-terminated), rdx = length
        .break rax == 0
        inc r13
        ; copy it so it ends with a 0 byte: next_token needs that
        .if rdx u> 255
            mov rdx, 255
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        lea rax, [line]
        mov [cursor], rax
        .while 1
            next_token cursor, " \t"    ; rax = word, rdx = its length
            .break rax == 0
            mov r14, rax
            mov r15, rdx
            parse_sdec r14              ; rax = value, rdx = first unused byte
            lea rcx, [r14 + r15]
            .if rdx == rcx              ; the whole word was a number
                add r12, rax
            .else
                print "line %d: '%S' is not a number\n", r13, r14, r15
            .endif
        .endw
    .endw
    print "sum = %d\n", r12
    sys_exit 0
```

Given this input (`sum_stdin.stdin`):

```text
10 20 30
-5 abc 7

  100
12x
```

```text
line 2: 'abc' is not a number
line 5: '12x' is not a number
sum = 162
```

Why copy each line into `line[]` first? [[read_line]] gives a pointer into its buffer and a length, with no 0 byte after the line, and [[next_token]] needs that 0 byte to know where to stop. [[mem_copy]] plus one `mov byte [...], 0` makes a proper string. ([[Strings - Length vs NUL-terminated]] explains the two kinds of string.)

## Exercises

1. **Powers.** Print a table of n, n², n³ and n³ in hex (as `0x00001b`) for n = 1 to 12, with the columns lined up.
2. **Sum the arguments.** Add up the numbers given as arguments; skip anything that is not a whole number, with a message on stderr, and say how many numbers were added.
3. **Calculator.** Read lines like `12 + 30` from stdin and print `12 + 30 = 42`. Support `+ - * / %` on signed numbers. For a line that cannot be worked out, say why: not a number, unknown operator, missing number, too much on the line, division by zero.

## Solutions

### 1. Powers

```nasm
; sol1_powers.asm - lesson 8, exercise 1: n, n squared, n cubed, n cubed in hex

%include "proc.inc"
%include "fmt.inc"

section .text
global _start

_start:
    print "%4s %6s %8s %10s\n", "n", "n^2", "n^3", "n^3 (hex)"
    mov rbx, 1
    .while rbx <= 12
        mov rax, rbx
        imul rax, rbx           ; n^2
        mov rcx, rax
        imul rcx, rbx           ; n^3
        print "%4d %6d %8d   0x%06x\n", rbx, rax, rcx, rcx
        inc rbx
    .endw
    sys_exit 0
```

```text
   n    n^2      n^3  n^3 (hex)
   1      1        1   0x000001
   2      4        8   0x000008
   3      9       27   0x00001b
   4     16       64   0x000040
   5     25      125   0x00007d
   6     36      216   0x0000d8
   7     49      343   0x000157
   8     64      512   0x000200
   9     81      729   0x0002d9
  10    100     1000   0x0003e8
  11    121     1331   0x000533
  12    144     1728   0x0006c0
```

`print` has no `#` flag (C's `%#x`), so `0x` is written by hand in front of `%06x`. Two `imul`s make the powers; the widths `%4d %6d %8d` keep the columns straight.

### 2. Sum the arguments

```nasm
; sol2_sumargs.asm - lesson 8, exercise 2: add the numbers given as arguments
; Words that are not whole numbers are named on stderr and skipped.

%include "proc.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .text
global _start

_start:
    args_init
    xor r12d, r12d              ; sum
    xor r13d, r13d              ; how many were numbers
    mov rbx, 1
    .while rbx u< [nk_argc]
        arg rbx
        mov r14, rax
        parse_sdec r14
        mov r15, rax
        .if rdx != r14 && byte [rdx] == 0   ; digits, and nothing after them
            add r12, r15
            inc r13
        .else
            eprint "skipping '%s': not a number\n", r14
        .endif
        inc rbx
    .endw
    print "%d numbers, sum %d\n", r13, r12
    sys_exit 0
```

With `10 -3 abc 25 4x 1000`:

```text
skipping 'abc': not a number
skipping '4x': not a number
4 numbers, sum 1032
```

The test "is it a number" is: `parse_sdec` read at least one digit (`rdx != r14`) **and** stopped at the end of the string (`byte [rdx] == 0`). `4x` fails the second part.

### 3. Calculator

```nasm
; sol3_calc.asm - lesson 8, exercise 3: a calculator
; Each line of input is  NUMBER OP NUMBER  (OP is + - * / %); the answer is
; printed, or why the line could not be worked out.

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"

section .bss
rd:     resb NkReader_size
line:   resb 256
cursor: resq 1

section .text
global _start

; number(word, len) -> rax = value, rdx = 1 if the word is a number
proc number, w, n
    parse_sdec qword [w]
    mov rcx, [w]
    add rcx, [n]
    .if rdx == rcx && qword [n] > 0
        mov edx, 1
    .else
        xor edx, edx
    .endif
endproc

; calculate() - work out the expression in line[]
proc calculate
    uses rbx, r12, r13, r14
    lea rax, [line]
    mov [cursor], rax
    next_token cursor, " \t"
    .if rax == 0
        return 0                        ; an empty line: nothing to say
    .endif
    invoke number, rax, rdx
    .if rdx == 0
        print "not a number at the start\n"
        return 0
    .endif
    mov r12, rax                        ; left
    next_token cursor, " \t"
    .if rax == 0 || rdx != 1
        print "expected an operator (+ - * / %%)\n"
        return 0
    .endif
    movzx r14d, byte [rax]              ; operator
    next_token cursor, " \t"
    .if rax == 0
        print "expected a second number\n"
        return 0
    .endif
    invoke number, rax, rdx
    .if rdx == 0
        print "the second operand is not a number\n"
        return 0
    .endif
    mov r13, rax                        ; right
    next_token cursor, " \t"
    .if rax != 0
        print "too much on the line\n"
        return 0
    .endif
    .if r14 == '+'
        lea rax, [r12 + r13]
    .elseif r14 == '-'
        mov rax, r12
        sub rax, r13
    .elseif r14 == '*'
        mov rax, r12
        imul rax, r13
    .elseif r14 == '/' || r14 == '%'
        .if r13 == 0
            print "division by zero\n"
            return 0
        .endif
        mov rax, r12
        cqo                             ; sign-extend into rdx for idiv
        idiv r13                        ; rax = quotient, rdx = remainder
        .if r14 == '%'
            mov rax, rdx
        .endif
    .else
        print "unknown operator '%c'\n", r14
        return 0
    .endif
    print "%d %c %d = %d\n", r12, r14, r13, rax
endproc

_start:
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        .if rdx u> 255
            mov rdx, 255
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        invoke calculate
    .endw
    sys_exit 0
```

Input:

```text
12 + 30
7 * -6
100 / 7
100 % 7
-9 / 2
5 / 0

hello + 1
3 ^ 4
1 + 2 + 3
2 -
```

```text
12 + 30 = 42
7 * -6 = -42
100 / 7 = 14
100 % 7 = 2
-9 / 2 = -4
division by zero
not a number at the start
unknown operator '^'
too much on the line
expected a second number
```

Things to notice:

- `idiv` divides the 128-bit number in `rdx:rax`; `cqo` fills `rdx` with copies of `rax`'s sign bit first, or a negative number would divide wrongly ([[IDIV]], [[CQO]]). `-9 / 2` is `-4`: it rounds toward zero, like C.
- Each check returns early with a message, so the arithmetic at the end only ever sees good input.
- `%%` in a format prints one `%` (in the operator message).

## Going further

- [[fmt.inc]] and [[print]]: every conversion and flag.
- [[str.inc]]: comparing, searching and splitting strings.
- [[Recipe - Process Command-Line Arguments]] and [[opts.inc]].

Next: [[Lesson 09 - Dynamic Memory and Data Structures]]
