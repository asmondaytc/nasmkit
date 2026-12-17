---
tags: [recipe, layer/args, layer/io]
---
# Recipe - Process Command-Line Arguments

**Goal:** read the arguments a program was started with, convert numbers, and print a usage message when they are wrong.

For options (`-v`, `--jobs=4`, `-h` ...) use [[opts.inc]] instead: a table of options and one call ([[Recipe - Command-Line Options]]). This recipe shows the arguments themselves.

Where the arguments are depends on how the program starts ([[Program Entry - _start vs main]]):

| Program | `argc` | `argv` | environment |
|---|---|---|---|
| `_start` (no libc) | `qword [rsp]` at entry | starts at `rsp + 8` | after `argv`'s 0 pointer: `rsp + 8*argc + 16` |
| `main` (libc) | `edi` (an `int`) | `rsi` | `rdx` (third argument of `main`) |

## The easy way: args.inc

[[args.inc]] records the arguments and the environment once and hands them out by number, the same in `_start` and `main` programs: [[args_init]] as the first line of `_start` ([[args_init_main]] in `main`), then [[arg]] `I` gives `argv[I]` or 0 after the last one, and [[env_get]] `NAME` looks up an environment variable.

```nasm
; argsum.asm - add up the numbers given, with args.inc; greet $USER
;   argsum NUMBER...
%include "args.inc"
%include "str.inc"
%include "fmt.inc"

section .text
global _start
_start:
    args_init                   ; first: records argc, argv and the environment
    xor r12d, r12d              ; r12 = sum
    mov r13, 1                  ; r13 = index; arg 0 is the program
.next:
    arg r13                     ; rax = argv[r13], or 0 after the last one
    test rax, rax
    jz .done
    mov rbx, rax
    parse_sdec rbx              ; rax = value, rdx = where it stopped
    .if rdx == rbx || byte [rdx] != 0
        eprint "argsum: not a whole number: '%s'\n", rbx
        quit 2
    .endif
    add r12, rax
    inc r13
    jmp .next
.done:
    .if r13 == 1
        fail "usage: argsum NUMBER..."
    .endif
    env_get "USER"              ; rax = the value, or 0 if not set
    .if rax == 0
        lea rax, [unknown]
    .endif
    print "%s: sum = %d\n", rax, r12
    quit 0

section .rodata
unknown: db "whoever you are", 0
```
```text
$ USER=ann build/argsum 10 -3 +35
ann: sum = 42
$ build/argsum 3 4x; echo "exit=$?"
argsum: not a whole number: '4x'
exit=2
$ build/argsum; echo "exit=$?"
usage: argsum NUMBER...
exit=1
```

- [[arg]] returns 0 past the end, so the loop needs no `argc`; the count is in `qword [nk_argc]` when you want it.
- [[parse_sdec]] takes an optional sign; `rdx == rbx` (no digits) or a byte other than 0 at `[rdx]` (`4x`) make the check strict.
- Keep the index and the sum in `r12`-`r15`/`rbx`: every macro clobbers `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`-`r11`.

The rest of this recipe shows where the arguments really are, and how to read them without any layer.

## The stack at `_start`

When the kernel starts a `_start` program, `rsp` points at this:

```text
rsp + 0                 argc                  number of arguments, including the program name
rsp + 8                 argv[0]  ->  "build/sum"
rsp + 16                argv[1]  ->  "10"
...
rsp + 8*argc + 8        0                     end of argv
rsp + 8*argc + 16       envp[0]  ->  "HOME=/home/you"
...                     0                     end of envp
```

Every `argv` and `envp` entry is a pointer to a NUL-terminated string. Read these values before anything changes `rsp`, or copy `rsp` into a register first. (The nasmkit macros push and pop in balanced pairs, so `rsp` is the same after each macro.)

## A `_start` program: sum the numbers given

```nasm
; sum.asm - add up the numbers given on the command line
;   sum NUMBER...
%include "io.inc"

section .text
global _start
_start:
    ; On entry: [rsp] = argc, [rsp+8] = argv[0], ..., argv[argc] = 0,
    ; then the environment pointers, then 0.
    mov r12, [rsp]              ; r12 = argc
    lea r13, [rsp + 8]          ; r13 = argv (array of char*)
    cmp r12, 2
    jb .usage                   ; no numbers given

    xor r14d, r14d              ; r14 = running total
    mov rbx, 1                  ; rbx = index; argv[0] is the program name
.next:
    cmp rbx, r12
    jae .done
    mov r15, [r13 + rbx*8]      ; r15 = argv[rbx]
    parse_udec r15              ; rax = value, rdx = first non-digit
    cmp rdx, r15
    je .bad                     ; no digits at all
    cmp byte [rdx], 0
    jne .bad                    ; trailing junk, e.g. "12x"
    add r14, rax
    inc rbx
    jmp .next

.done:
    print_lit "sum = "
    print_udec r14
    print_nl
    sys_exit 0

.bad:
    eprint_lit "sum: not a number: "
    eprint_cstr r15
    eprint_lit 10
    sys_exit 2
.usage:
    fail "usage: sum NUMBER..."
```
```text
$ build/sum 10 20 12
sum = 42
$ build/sum 7
sum = 7
$ build/sum 3 4x; echo "exit=$?"
sum: not a number: 4x
exit=2
$ build/sum; echo "exit=$?"
usage: sum NUMBER...
exit=1
$ build/sum ""; echo "exit=$?"
sum: not a number: 
exit=2
```

### Step by step

1. **Get `argc` and `argv`.** `mov r12, [rsp]` and `lea r13, [rsp + 8]`. They go in `r12`/`r13` because no syscall or `io.inc` macro changes those registers ([[Clobbered Registers]]).
2. **Check the count.** `argc` includes the program name, so "at least one number" is `argc >= 2`. Otherwise [[fail]] prints the usage line to stderr and exits with status 1.
3. **Iterate.** Index `rbx` from 1 to `argc - 1`; `argv[rbx]` is `[r13 + rbx*8]`. (Alternatively walk the pointers until the 0 that ends `argv`.)
4. **Convert with [[parse_udec]].** It reads decimal digits from the string and returns the value in `rax` and the address of the first non-digit in `rdx`. Two checks make it strict:
   - `rdx` equal to the start: there were no digits at all (an empty string, or `-5`).
   - `byte [rdx]` not 0: something follows the digits (`4x`, `12.5`).
5. **Report a bad argument** with [[eprint_lit]] and [[eprint_cstr]], then exit with a status of your choice: [[sys_exit]] `2` is a common convention for usage errors.

`parse_udec` does not detect overflow: more than 20 digits wrap around silently. Limit the length (`rdx - start <= 19`) if that matters.

## A `main` program: arguments and environment with libc

In a `main` program the C runtime has already found `argc`, `argv` and `envp` and passes them as the three arguments of `main`.

```nasm
; args_main.asm - list arguments in a main program (libc)
%include "ccall.inc"

extern printf, getenv

section .rodata
cstr fmt_arg,  "argv[%d] = %s", 10
cstr fmt_home, "HOME = %s", 10
cstr name_home, "HOME"

section .text
global main
; int main(int argc, char **argv, char **envp)
cfunc main
    mov r12d, edi               ; r12 = argc (int: 32 bits)
    mov r13, rsi                ; r13 = argv
    xor ebx, ebx                ; rbx = index
.next:
    cmp ebx, r12d
    jae .env
    ccall printf, fmt_arg, rbx, qword [r13 + rbx*8]
    inc ebx
    jmp .next
.env:
    ccall getenv, name_home     ; rax = char* or NULL
    test rax, rax
    jz .done
    ccall printf, fmt_home, rax
.done:
    xor eax, eax                ; return 0
cret
```
```text
$ HOME=/home/user build/args_main one "two words" 3
argv[0] = build/args_main
argv[1] = one
argv[2] = two words
argv[3] = 3
HOME = /home/user
```

### Step by step

1. [[cfunc]] `main` saves `rbx` and `r12`-`r15`; copy `edi` and `rsi` there straight away, because the first [[ccall]] overwrites them.
2. `argc` is an `int`: use the 32-bit register (`edi`, `r12d`). Writing a 32-bit register clears the upper half, so `r12` holds the same value.
3. `qword [r13 + rbx*8]` is `argv[rbx]`, passed straight to `printf` as a `char*`.
4. `getenv` looks a variable up by name and returns a pointer or 0 (`NULL`).
5. With libc, `strtol` and `strtoul` convert numbers with sign, base and overflow checks: see [[Recipe - Call Any C Function]].

## Shorter with parse_sdec and print

[[parse_sdec]] (from [[str.inc]]) reads an optional sign and the digits and returns where it stopped, which makes strict checking two comparisons; [[print]] and [[eprint]] format the results:

```nasm
; sum.asm - add up numbers given on the command line, with checking
%include "str.inc"
%include "fmt.inc"

section .text
global _start
_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv
    cmp r12, 2
    jb .usage
    xor r15d, r15d              ; sum
    mov r14, 1
.next:
    cmp r14, r12
    jae .done
    mov rbx, [r13 + r14*8]
    parse_sdec rbx              ; accepts -12 and +7 too
    cmp rdx, rbx
    je .bad                     ; no digits
    cmp byte [rdx], 0
    jne .bad                    ; trailing junk: "12abc"
    add r15, rax
    inc r14
    jmp .next
.done:
    dec r12
    print "%d numbers, sum %d\n", r12, r15
    sys_exit 0
.bad:
    eprint "%s: not a whole number\n", rbx
    sys_exit 1
.usage:
    eprint "usage: sum NUMBER...\n"
    sys_exit 2
```

Run as `./build/sum 10 -3 +25`, then `./build/sum 4 x7`:

```text
3 numbers, sum 32
x7: not a whole number
```

- `rdx == rbx` after `parse_sdec` means no digits at all; a non-zero byte at `[rdx]` means something follows the number (`12abc`).
- Options such as `--verbose` can be recognised with [[str_starts]] or [[str_eq]], and `name=value` arguments split with [[str_chr]].

## Variations

- **Options:** use [[opts.inc]] ([[Recipe - Command-Line Options]]). By hand: compare `argv[i]` with `-v` as a 2-byte word plus a terminating 0: `cmp word [r15], '-v'` / `jne` / `cmp byte [r15 + 2], 0`, and shift the remaining arguments by advancing the index.
- **A default when an argument is missing:** load the default first, then overwrite it only if `argc` is large enough. [[Example - echo_server]] does this for its port.
- **The program's own name:** `argv[0]` (`[rsp + 8]`) is what the user typed, which makes a good prefix for error messages.
- **Environment in a `_start` program:** [[env_get]] `"NAME"` after [[args_init]]. By hand: `lea r14, [rsp + 8*r12 + 16]` with `argc` in `r12`, then walk the pointers until 0. Each entry is a `NAME=value` string. [[Recipe - Run Another Program]] passes this array on to a child.
- **Signed numbers:** [[parse_sdec]] (above); print with [[print_sdec]] or `print "%d"`.

## See also
- [[args.inc]]: [[args_init]], [[arg]], [[env_get]]
- [[parse_sdec]], [[print]], [[str_eq]], [[str_starts]]
- [[Program Entry - _start vs main]]
- [[Example - hello]], [[Example - cat]], [[Example - echo_server]]
- [[Error Handling]]
- [[parse_udec]], [[nk_parse_udec]]
