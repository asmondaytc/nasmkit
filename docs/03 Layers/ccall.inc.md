---
tags: [layer]
file: include/ccall.inc
---
# ccall.inc

Calling C from NASM. [[ccall]] calls any C function with up to six integer or pointer arguments; [[ccallf]] adds up to eight `double` arguments; [[cfunc]] and [[cret]] write functions that C can call (`main`, callbacks). The macros handle the System V AMD64 calling convention for you: argument registers, 16-byte stack alignment and the `al` register for variadic functions.

```nasm
%include "ccall.inc"
extern printf           ; declare every C function you call
```

## When to use it
- To use libc (`printf`, `malloc`, `qsort`, `strtol`, `getenv`, `time`…), libm (`sin`, `sqrt`) or any other C library.
- Indirectly through [[ncurses.inc]], [[gtk.inc]] and [[sdl2.inc]], which include it.
- Not needed for pure system-call programs: [[syscalls.inc]], [[io.inc]] and [[file.inc]] work without libc.

## What it includes
- [[syscalls.inc]].
- Included by [[ncurses.inc]], [[gtk.inc]] and [[sdl2.inc]].

## Linking
- Define **`global main`** (not `_start`) and write it with [[cfunc]]. `nkbuild` sees `global main` and links with `gcc -no-pie`, which adds libc and the C start-up code.
- libc is linked automatically. Other libraries: add a comment line such as `; nk-libs: -lm` (libm) or `; nk-libs: -lcrypto`. The three GUI/terminal layers are detected from their `%include`.
- See [[Building with nkbuild#Linking rules]] and [[Program Entry - _start vs main]].

## Macros
| Macro | What it does |
|---|---|
| [[ccall]] | call a C function with up to 6 integer/pointer arguments; `rax` = result |
| [[ccallf]] | the same plus up to 8 `double` arguments: `ccallf f, {ints}, {doubles}`; `xmm0` = double result |
| [[ccall_raw]] | align the stack, set `al`, call: arguments already in registers |
| [[cfunc]] | start a C-callable function: label, `rbp` frame, save rbx and r12–r15 |
| [[cret]] | end a `cfunc`: restore the registers and return |

[[g_signal_connect]] (in [[gtk.inc]]) is built on `ccall`.

## Constants
| Name | Value | Use |
|---|---|---|
| `TRUE` | 1 | C `true`, GLib `gboolean` |
| `FALSE` | 0 | C `false` |
| `NULL` | 0 | null pointer |

These are listed with the GTK constants in [[GTK and GDK Constants]].

## Externs
None: declare each C function you use with `extern`. The GUI/terminal layers declare theirs.

## The calling convention in one table
| | Integers and pointers | Doubles |
|---|---|---|
| Arguments | rdi, rsi, rdx, rcx, r8, r9 | xmm0 … xmm7 |
| Result | rax (and rdx) | xmm0 |
| Callee may change | rax, rcx, rdx, rsi, rdi, r8–r11 | all xmm registers |
| Callee preserves | rbx, rbp, r12–r15, rsp | none |
| Stack | `rsp` a multiple of 16 at the `call` | |
| Variadic functions | `al` = number of xmm registers used | |

More in [[Registers and Calling Conventions]], [[Stack Alignment]] and [[Doubles and SSE Registers]].

## Minimal program
```nasm
; l_ccall.asm - ccall.inc: call libc
%include "ccall.inc"

extern printf, getenv, strlen

cstr fmt,  "%s is %ld characters long", 10
cstr name, "HOME"

section .text
global main
cfunc main
    ccall getenv, name              ; rax = char* or NULL
    test rax, rax
    jz .done
    mov rbx, rax                    ; rbx survives C calls
    ccall strlen, rbx               ; libc strlen: rax = length
    ccall printf, fmt, name, rax
.done:
    xor eax, eax                    ; main returns 0
cret
```
Run with `HOME=/home/user`:
```text
HOME is 10 characters long
```

## Notes
- **Strings for C end with a 0 byte.** [[cstr]] adds it. Strings from [[print_lit]] or plain `db` have none.
- **Mixing `printf` and nasmkit printing.** `printf` output is buffered by libc; `print_*` macros write immediately. Mixed output can come out of order. Call `ccall fflush, 0` before switching, or use only one kind.
- **Return from `main`** instead of calling [[sys_exit]], so libc flushes its buffers. Exit status = `eax`.
- **Callbacks** passed to C (comparison functions, GTK handlers, `atexit` functions) must be written with [[cfunc]]/[[cret]] or follow the same rules by hand.
- [[io.inc]] defines a `strlen` macro. With both included, `ccall strlen, x` still calls the C function; a line that *starts* with `strlen` uses the macro.

## See also
- [[Recipe - Call Any C Function]]
- [[Registers and Calling Conventions]]
- [[ncurses.inc]], [[gtk.inc]], [[sdl2.inc]]
