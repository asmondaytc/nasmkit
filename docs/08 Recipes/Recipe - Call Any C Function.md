---
tags: [recipe, layer/ccall]
---
# Recipe - Call Any C Function

**Goal:** call a function from libc, libm or any other C library: integer, pointer and double arguments, variadic functions such as `printf`, return values, out-parameters and callbacks.

## The recipe in four lines

1. The program defines `global main` (so it is linked by `gcc` with libc) and includes [[ccall.inc]] (or a layer that includes it: [[gtk.inc]], [[sdl2.inc]], [[ncurses.inc]]).
2. Declare the function: `extern name`.
3. If it lives outside libc, add its library to the link: a comment line `; nk-libs: -lm` ([[Building with nkbuild#Linking rules]]).
4. Call it: [[ccall]] `name, args...` for integers and pointers, [[ccallf]] `name, {ints}, {doubles}` when there are `double` arguments.

## The program

```nasm
; cdemo.asm - calling C library functions: libc and libm
; nk-libs: -lm
%include "ccall.inc"

extern printf, strtol, qsort, sqrt, pow     ; any C function: declare it extern

section .rodata
cstr fmt_int,    "printf: %d + %d = %d, name = %s", 10
cstr name,       "nasmkit"
cstr fmt_double, "sqrt(2) = %.6f, pow(2, 10) = %.0f", 10
cstr number,     "  -1234xyz"
cstr fmt_strtol, "strtol: %ld, rest = '%s'", 10
cstr fmt_item,   "%ld "
cstr nl,         10

section .data
values: dq 42, -7, 19, 0, 1000, 3
%define NVALUES 6

section .bss
endptr: resq 1                  ; char* written by strtol
sq:     resq 1                  ; a double saved across calls

section .text
global main

; int compare(const void *a, const void *b) - for qsort, on int64 values
;   a leaf function that uses only rax, rcx, rdi, rsi: no saving needed
compare:
    mov rax, [rdi]
    mov rcx, [rsi]
    cmp rax, rcx
    setg al                     ; al = 1 if a > b
    setl cl                     ; cl = 1 if a < b
    sub al, cl                  ; 1, 0 or -1
    movsx eax, al
    ret

cfunc main
    ; 1. integer and pointer arguments: ccall, up to 6, any operand
    ccall printf, fmt_int, 2, 3, 5, name

    ; 2. a double result comes back in xmm0
    ccallf sqrt, {}, {2.0}          ; xmm0 = sqrt(2.0)
    movsd [sq], xmm0                ; keep it: the next call overwrites xmm0
    ccallf pow, {}, {2.0, 10.0}     ; xmm0 = 1024.0
    ; 3. variadic with doubles: ccallf sets al = number of xmm registers
    ccallf printf, {fmt_double}, {qword [sq], xmm0}

    ; 4. out-parameters: pass the address where C should write
    ccall strtol, number, endptr, 10    ; rax = long
    ccall printf, fmt_strtol, rax, qword [endptr]

    ; 5. a callback: qsort calls compare(a, b) many times
    ccall qsort, values, NVALUES, 8, compare
    xor ebx, ebx
.print:
    ccall printf, fmt_item, qword [values + rbx*8]
    inc ebx
    cmp ebx, NVALUES
    jb .print
    ccall printf, nl

    xor eax, eax                    ; return 0 from main
cret
```

```sh
tools/nkbuild cdemo.asm && build/cdemo
```

`nkbuild` reads the `nk-libs` line and adds `-lm` to the `gcc` command:

```text
+ gcc -no-pie -g -o .../build/cdemo .../build/cdemo.o .../libnasmkit.a -lm
```
```text
printf: 2 + 3 = 5, name = nasmkit
sqrt(2) = 1.414214, pow(2, 10) = 1024
strtol: -1234, rest = 'xyz'
-7 0 3 19 42 1000
```

## Step by step

### 1. Integer and pointer arguments
[[ccall]] `FUNC, a1, ..., a6` puts the arguments in `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, the System V order ([[Registers and Calling Conventions]]). Each argument may be a register, an immediate, a label (an address, as for strings) or a sized memory operand such as `qword [values + rbx*8]`, in any combination ([[How Macro Arguments Are Passed]]). `ccall` also aligns the stack to 16 bytes, which C functions may rely on ([[Stack Alignment]]), and sets `al = 0`.

C `int` arguments are 32 bits: passing a 64-bit register is fine, the function reads the low half. Strings must be NUL-terminated: define them with [[cstr]] ([[Strings - Length vs NUL-terminated]]).

At most six integer arguments fit in registers. For a function with more, push the extra ones yourself (last first, keeping the stack aligned), load the six registers, and use [[ccall_raw]].

### 2. Variadic functions
`printf`, `g_snprintf`, `printw` and friends read `al` to know how many vector registers carry arguments. `ccall` sets it to 0; [[ccallf]] sets it to the number of doubles. Forgetting this is the classic crash when calling `printf` from assembly by hand.

### 3. Return values
| C return type | Where |
|---|---|
| `int`, `unsigned` (32-bit) | `eax`; the upper half of `rax` is not guaranteed to be 0 |
| `bool`, `char` (8-bit) | `al` only: the other 56 bits of `rax` can hold anything, so test `al` (`test al, al`), never `eax` |
| `long`, pointers, `size_t` | `rax` |
| `double` | `xmm0` |
| `float` | low 32 bits of `xmm0` |
| a small struct | `rax` and `rdx` (up to 16 bytes of integers) |

`movsxd rax, eax` extends a signed `int`; `mov eax, eax` zero-extends an unsigned one.

### 4. Double arguments and results
[[ccallf]] `FUNC, {int args}, {double args}` loads up to 8 doubles into `xmm0`-`xmm7`. A double may be a literal with a decimal point (`2.0`), an `xmm` register, or `qword [mem]`. Either group may be empty: `{}`. The result of `sqrt` is in `xmm0`; it is saved in memory with `movsd [sq], xmm0` because the next call reuses `xmm0`. **All `xmm` registers are caller-saved**: none survive a C call. See [[Doubles and SSE Registers]].

### 5. Mixing ints and doubles
In `ccallf printf, {fmt_double}, {qword [sq], xmm0}` the format string goes in `rdi` and the two doubles in `xmm0` and `xmm1`; `al` = 2. The integer and double groups are numbered independently, as in C: `f(int a, double b, int c)` takes `a` in `rdi`, `b` in `xmm0`, `c` in `rsi`.

### 6. Out-parameters
`strtol(str, &end, base)` writes a pointer through its second argument. Pass the address of a `resq` variable (`endptr`) and read it after the call.

### 7. Callbacks
`qsort` calls `compare(a, b)` with pointers to two elements and expects a negative, zero or positive `int` in `eax`. A callback is a plain function using the C convention. This one uses only `rax`, `rcx`, `rdi`, `rsi`, which C lets a function destroy, so it needs no prologue. A callback that uses `rbx`, `rbp` or `r12`-`r15`, or calls other functions, should be written with [[cfunc]] / [[cret]], which save them ([[Example - gtk_hello]]).

### 8. Registers across calls
A C function may change `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`-`r11` and all `xmm` registers. It preserves `rbx`, `rbp`, `r12`-`r15`. That is why the loop index is `ebx`: it survives the `printf` calls. ([[Clobbered Registers]])

## Variations

- **A data symbol:** library variables are memory, not functions. `extern stdscr` then `qword [stdscr]` reads the pointer it holds; `extern environ` gives the environment.
- **Another library:** find its link flags with `pkg-config --libs NAME` and put them on the `; nk-libs:` line, e.g. `; nk-libs: -lz` for zlib.
- **Functions with `float` (not `double`) parameters:** convert with `cvtsd2ss xmm0, xmm0` and load the register yourself, then [[ccall_raw]] `FUNC, 1`.
- **errno:** C functions report errors through the thread-local `errno`; `extern __errno_location` and `ccall __errno_location` returns its address (an `int*`).
- **`printf` and nasmkit printing together:** libc buffers `printf` output, while [[print_lit]] and the other nasmkit macros write immediately, so their output can appear out of order. Call `fflush(0)` (`extern fflush`, `ccall fflush, 0`) before switching. [[or_die]] and [[fail]] exit at once, without flushing.
- **Name clashes:** `io.inc` defines a macro called `strlen`. With `extern strlen`, `ccall strlen, ptr` still calls the C function (the result was checked), but NASM prints `warning: multi-line macro 'strlen' exists, but not taking 0 parameters`. The warning is harmless; avoid it by using the nasmkit macro (`strlen ptr`) or by not including `io.inc`.

## See also
- [[ccall.inc]], [[ccall]], [[ccallf]], [[ccall_raw]], [[cfunc]], [[cret]]
- [[Program Entry - _start vs main]]
- [[Doubles and SSE Registers]]
- [[Building with nkbuild]]
