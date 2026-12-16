---
tags: [nasm, reference, preprocessor]
---
# Repetition

`%rep N` … `%endrep` makes the preprocessor repeat a block of lines N times. With `%assign` counters it generates tables, unrolled loops and numbered labels at assembly time; with `%rotate` it walks macro arguments; `%exitrep` leaves early. For repeating a single line, `times` is shorter ([[Data Definition Pseudo-instructions#times]]).

## Syntax

```nasm
%rep COUNT
    lines...
%endrep
```

- COUNT is a preprocessor expression: numbers, `%define`/`%assign` macros, `%0` inside a macro. Not labels or `equ` symbols.
- `%rep 0` produces nothing. A negative count produces nothing and warns: `` negative `%rep' count: -1 [-w+pp-rep-negative] ``.
- `%rep` blocks nest.
- There is no `%while` in NASM 3.01 (`%ifdirective %while` is false). Write a large `%rep` with an `%exitrep` instead.
- The maximum count is 1,000,000 by default. Change it with `--limit-rep N` or `%pragma limit rep N`; over the limit: `` `%rep' count 10 exceeds limit (currently 5) ``.

## %exitrep

`%exitrep` ends the innermost `%rep` immediately, normally from inside an `%if`:

```nasm
%assign p 1
%rep 64
  %if p > 0xFFFFFFFF
    %exitrep
  %endif
        dd p
  %assign p p * 2
%endrep
```

## Counters

`%rep` has no loop variable of its own. Keep one with `%assign`:

```nasm
squares:
%assign i 0
%rep 16
        dw i * i
%assign i i + 1
%endrep
```

## Labels inside %rep

A plain label inside a `%rep` is defined once per repetition, which fails:

```text
rl1.asm:2: error: label `l' inconsistently redefined
```

`%%` labels are only for macros (`` `%%l': not in a macro call ``). Ways out:

- Build the name from the counter with `%[...]`: `msg%[i]:` gives `msg0`, `msg1`, ….
- Put the body in a multi-line macro and call it from the `%rep`; each call gets fresh `%%` labels.

## %rep with %rotate in macros

Inside a multi-line macro, `%rep %0` with `%rotate 1` visits each argument once. nasmkit's argument loader ([[How Macro Arguments Are Passed]]) and NASM's own `global`/`extern` are built this way:

```nasm
%macro __nk_load_sys 0-6.nolist     ; syscalls.inc
  %rep %0
    push %1
    %rotate 1
  %endrep
  ...
%endmacro
```

And [[ccall.inc]] uses a fixed-count `%rep 16` with a counter to compare an argument against `xmm0` … `xmm15`, and a counting-down `%rep` to pop doubles into `xmm(N-1)` … `xmm0`:

```nasm
%macro __nk_pop_doubles 1.nolist
  %assign %%i %1
  %rep %1
    %assign %%i %%i - 1
    movsd xmm%[%%i], [rsp]
    add rsp, 8
  %endrep
%endmacro
```

## A complete example

```nasm
; rep.asm - tables generated at assembly time with %rep
%include "io.inc"

section .rodata
; squares[i] = i*i for i = 0..15
squares:
%assign i 0
%rep 16
        dw i * i
%assign i i + 1
%endrep

; powers of two that fit in a dword, stopping early with %exitrep
pow2:
%assign p 1
%rep 64
  %if p > 0xFFFFFFFF
    %exitrep
  %endif
        dd p
  %assign p p * 2
%endrep
N_POW2  equ ($ - pow2) / 4

; numbered labels: msg0, msg1, msg2
%assign i 0
%rep 3
msg%[i]: db "message ", '0' + i, 10
%assign i i + 1
%endrep

section .text
global _start
_start:
        movzx   eax, word [squares + 2*12]      ; 144
        print_udec rax
        print_nl
        print_udec N_POW2                       ; 32
        print_nl
        mov     eax, [pow2 + 4*(N_POW2 - 1)]   ; 2147483648
        print_udec rax
        print_nl
        sys_write STDOUT, msg2, 10
        sys_exit 0
```
```text
144
32
2147483648
message 2
```

## Seeing what %rep produced

The listing marks each generated line with its nesting level, `<1>`, `<2>`… Nested `%rep 2` blocks:

```text
    17                              <1> db 9
    18                              <1> %endrep
    17 00000003 09                  <2> db 9
    17 00000004 09                  <2> db 9
```

`nasm -E` shows the flat result. See [[Listing Files and Preprocessor Output]].

## %rep versus times versus a run-time loop

| | `times N line` | `%rep N` … `%endrep` | a loop in code |
|---|---|---|---|
| Repeats | one line | any block, with changing values | at run time |
| Count known | at assembly (first pass) | at preprocessing | at run time |
| Can vary per repetition | only through `$` | yes, `%assign` counters | yes |
| Code size | N copies | N copies | one copy |

Unrolling a loop with `%rep` makes code bigger; it is rarely faster on modern CPUs unless the body is tiny. See [[Instruction Performance Basics]].

## See also
- [[Multi-line Macros]]
- [[Single-line Macros]]
- [[Conditional Assembly]]
- [[Data Definition Pseudo-instructions]]
