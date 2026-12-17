---
tags: [nasm, reference, preprocessor]
---
# Include Files and Search Paths

`%include` pulls another source file in at that point; `-I` and `NASMENV` control where NASM looks; `%pathsearch` and `%depend` let macros find files and record dependencies; `-P` pre-includes a file; and `%use` loads one of NASM's built-in macro packages (`altreg`, `smartalign`, `fp`, `ifunc`, `masm`, `vtern`). nasmkit's layers are include files: `%include "io.inc"`.

## %include

```nasm
%include "syscalls.inc"
%include 'io.inc'           ; either quote style
```

Angle brackets (`%include <io.inc>`) are **not** accepted: `` `%include' expects a file name ``.

The file's text replaces the `%include` line. Included files can include others. Errors inside them are reported with the included file's name and line.

A missing file is an error:

```text
t7.asm:1: error: unable to open include file `nothere.inc': No such file or directory
```

## Where NASM looks

Tested with NASM 3.01, the search order is:

1. the **current working directory** (where you ran `nasm`), as the name is written;
2. each `-I` directory, in command-line order;
3. directories from `-I` options inside the `NASMENV` environment variable.

> [!important] Not relative to the including file
> NASM does **not** look in the directory of the file that contains the `%include`. With `inc/a.inc` containing `%include "b.inc"`, NASM opens `./b.inc` (the current directory) before anything else, and fails if there is none, even when `inc/b.inc` exists:
> ```text
> inc/a.inc:1: error: unable to open include file `b.inc': No such file or directory
> ```
> Likewise `nasm other/t3.asm` cannot find `other/x.inc` from `%include "x.inc"` unless you add `-Iother/`.

That is why [[Building with nkbuild]] passes two `-I` options:

```sh
nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I "$ROOT/include/" -I "$srcdir/" -MD "$dep" -MT "$obj" -o "$obj" "$src"
```

so a program finds both the nasmkit layers and files next to itself, wherever you run it from. In NASM 3.01 the trailing `/` on `-I` is optional (`-Iinc` and `-Iinc/` both worked); older NASM versions required it, so nasmkit keeps it.

`NASMENV` holds default options: `NASMENV="-Iinc/" nasm ...` behaves like adding `-Iinc/`.

## Include guards

Including the same file twice defines everything twice. Every nasmkit layer is wrapped in a guard so that `term_ansi.inc` can include `io.inc`, which includes `syscalls.inc`, without trouble:

```nasm
%ifndef NASMKIT_IO_INC
%define NASMKIT_IO_INC

%include "syscalls.inc"
...

%endif ; NASMKIT_IO_INC
```

Use the same pattern in your own include files. See [[Recipe - Add a New Macro]].

## Pre-including: -P and --before

```sh
nasm -Pconfig.inc prog.asm            # as if prog.asm started with %include "config.inc"
nasm --include config.inc prog.asm    # same
nasm --before '%define DEBUG 1' prog.asm
```

See [[NASM Command Line]].

## %pathsearch and %depend

```nasm
%pathsearch P "io.inc"     ; P = '/home/you/nasmkit/include/io.inc'
%pathsearch R "nothere.inc"; not found: R = "nothere.inc" (the name, unchanged)
%depend "data.bin"         ; add data.bin to the -M dependency output
```

Both have function forms: `%pathsearch("io.inc")`, `%depend("data.bin")`, used together in NASM's own `incbin`:

```nasm
%imacro incbin 1-2+.nolist 0
%? %depend(%pathsearch(%1)),%2
%endmacro
```

So `incbin` follows the same search order as `%include`, and the file it reads appears in the dependency list. With `nasm -M` the dependency line for a file that uses `%depend "data.bin"` and includes `inc/a.inc`:

```text
t4.o : t4.asm data.bin inc/a.inc b.inc
```

nkbuild uses `-MD` to keep these lists and rebuild only when something changed ([[Building with nkbuild#Incremental builds]]).

## Standard macro packages

`%use NAME` (or `%use "NAME"`) loads a package built into NASM. Using a package twice is harmless. `%ifusable NAME` tests whether a package exists, `%ifusing NAME` whether it is loaded; each sets a `__?USE_NAME?__` macro. An unknown name: `` unknown `%use' package: `nasm64' ``.

| Package | Gives you |
|---|---|
| `altreg` | Intel-style numbered register names: `r0`…`r7` = `rax rcx rdx rbx rsp rbp rsi rdi`; suffixes `d` (32-bit), `w` (16), `b`/`l` (low byte), `h` (high byte: `r0h` = `ah`); `r8l`… = `r8b`… |
| `smartalign` | replaces `align` in code with multi-byte NOP padding; `alignmode generic \| nop \| k7 \| k8 \| p6 [, jmp-threshold \| nojmp]` |
| `fp` | names `Inf`, `NaN`, `QNaN`, `SNaN`; functions `float8()`, `float16()`, `bfloat16()`, `float32()`, `float64()`, `float80m()`, `float80e()`, `float128l()`, `float128h()`; the `bf16` data directive |
| `ifunc` | integer log functions `ilog2()`, `ilog2e()`, `ilog2w()`, `ilog2f()`, `ilog2c()`, `ilog2fw()`, `ilog2cw()` |
| `masm` | MASM compatibility: `ptr`, `offset`, `flat`, `proc`/`endp`, `segment`/`ends`, `end`, `tbyte`, `st(x)`; also sets `default rel` |
| `vtern` | lets `vpternlogd`/`vpternlogq` take a logic expression over `a`, `b`, `c` instead of an immediate |

Assembled examples:

```nasm
%use altreg
        mov r0, r1              ; 48 89 C8   mov rax, rcx
        mov r3d, r7d            ; 89 FB      mov ebx, edi
        mov r1b, r2h            ; 88 F1      mov cl, dh

%use fp
        bf16 1.5, 2.0           ; C0 3F 00 40   (bfloat16)
        dd float32(Inf)         ; 00 00 80 7F
        dq NaN                  ; 00 00 00 00 00 00 F8 7F

%use masm
        mov eax, dword ptr [x]  ; now accepted; RIP-relative because masm sets default rel
        mov rax, offset x       ; offset is ignored: the address of x

%use vtern
        vpternlogd zmm0, zmm1, zmm2, (a & b) | c   ; immediate F8 computed for you

%use smartalign
alignmode p6
        nop
        align 16                ; 0F 1F 84 00 00 00 00 00  0F 1F 80 00 00 00 00: two long NOPs
```

`smartalign` matters for code that is aligned for speed: a run of fifteen 1-byte `nop`s costs more to decode than two long NOPs. `ifunc` is shown in [[Expressions and Operators#Special operators and functions]]; `fp` in [[Floating-point Constants]].

## nasmkit's include files

| File | Includes | See |
|---|---|---|
| `args.inc` | `syscalls.inc` | [[args.inc]] |
| `buf.inc` | `syscalls.inc`, `fmt.inc` | [[buf.inc]] |
| `ccall.inc` | `syscalls.inc` | [[ccall.inc]] |
| `debug.inc` | `proc.inc` | [[debug.inc]] |
| `dir.inc` | `syscalls.inc`, `io.inc`, `str.inc`, `proc.inc` | [[dir.inc]] |
| `file.inc` | `syscalls.inc`, `io.inc`, `proc.inc` | [[file.inc]] |
| `fmt.inc` | `syscalls.inc`, `io.inc`, `proc.inc` | [[fmt.inc]] |
| `game.inc` | `sdl2.inc` | [[game.inc]] |
| `gtk.inc` | `ccall.inc` | [[gtk.inc]] |
| `hash.inc` | `syscalls.inc`, `io.inc`, `proc.inc` | [[hash.inc]] |
| `heap.inc` | `syscalls.inc`, `str.inc` | [[heap.inc]] |
| `ini.inc` | `syscalls.inc` | [[ini.inc]] |
| `io.inc` | `syscalls.inc`, `proc.inc` | [[io.inc]] |
| `map.inc` | `syscalls.inc` | [[map.inc]] |
| `ncurses.inc` | `ccall.inc`, `fmt.inc` | [[ncurses.inc]] |
| `net.inc` | `syscalls.inc`, `io.inc`, `proc.inc` | [[net.inc]] |
| `opts.inc` | `syscalls.inc`, `fmt.inc` | [[opts.inc]] |
| `proc.inc` | `ccall.inc`, `io.inc` | [[proc.inc]] |
| `random.inc` | `syscalls.inc` | [[random.inc]] |
| `regex.inc` | `syscalls.inc`, `str.inc` | [[regex.inc]] |
| `sdl2.inc` | `ccall.inc` | [[sdl2.inc]] |
| `simd.inc` | `syscalls.inc` | [[simd.inc]] |
| `spawn.inc` | `syscalls.inc`, `io.inc` | [[spawn.inc]] |
| `str.inc` | `syscalls.inc`, `io.inc`, `proc.inc` | [[str.inc]] |
| `syscalls.inc` | nothing; sets `default rel` | [[syscalls.inc]] |
| `term_ansi.inc` | `syscalls.inc`, `io.inc` | [[term_ansi.inc]] |
| `test.inc` | `fmt.inc`, `proc.inc`, `args.inc`, `debug.inc` | [[test.inc]] |
| `thread.inc` | `syscalls.inc`, `io.inc` | [[thread.inc]] |
| `time.inc` | `syscalls.inc` | [[time.inc]] |
| `vec.inc` | `syscalls.inc` | [[vec.inc]] |

Each layer includes what it uses, so including one layer is enough; the guards make repeats harmless.

Including `ncurses.inc`, `gtk.inc`, `sdl2.inc` or `game.inc` also tells nkbuild which libraries to link ([[Building with nkbuild#Linking rules]]).

## See also
- [[NASM Command Line]]
- [[Building with nkbuild]]
- [[Standard Macros and Predefined Symbols]]
- [[Data Definition Pseudo-instructions]]: `incbin`
- [[Preprocessor String Functions]]
