---
tags: [nasm, reference]
---
# Sections and Directives

Assembler directives control where code and data go and how symbols are seen by the linker: `section`, `bits`, `default`, `global`, `extern`, `common`, `static`, `required`, `cpu`, `float`, `absolute`, `align`/`alignb`, `[warning]` and `%pragma`. For a gentler introduction to the four usual sections, read [[Sections and Data]] first.

## Primitive and macro forms

Most directives exist in two forms:

| Form | Example | What it is |
|---|---|---|
| primitive, in square brackets | `[section .rodata]` | the raw directive, handled by the assembler |
| user-level, no brackets | `section .rodata` | a **standard macro** that does extra work, then emits the primitive |

The difference matters for `section`. The `section` macro is defined in NASM 3.01 as (from `nasm -Lb` listing output):

```nasm
%imacro section 1+.nolist
%define __?SECT?__ [section %1]
__?SECT?__
%endmacro
```

So `section .data` switches section **and** records it in `__?SECT?__` (alias `__SECT__`). `[section .data]` switches without recording. Macros use this to drop data into another section and come back to wherever the caller was:

```nasm
%macro say 1+
  [section .rodata]          ; primitive form: __SECT__ is NOT changed
  %%msg:  db %1
  %%len   equ $ - %%msg
  __SECT__                   ; back to whatever section the caller was in
  sys_write STDOUT, %%msg, %%len
%endmacro
```

nasmkit's [[cstr]] and [[print_lit]] work exactly this way. `nasm -E` shows what `cstr path, "/etc/hostname"` becomes inside `.text`:

```nasm
 [section .rodata]
 ..@3.s: db "/etc/hostname"
 path equ ..@3.s
 path_len equ $ - ..@3.s
 db 0
 [section .text]
```

`global`, `extern`, `static`, `common`, `required` are also macros: they accept a list and emit one primitive per name (`%rep %0` / `%rotate 1`, see [[Multi-line Macros]]). `bits`, `cpu`, `default` and `absolute` are thin wrappers.

## section

```nasm
section NAME [attributes...]
segment NAME [attributes...]      ; same thing
```

Switches the output to section `NAME`, creating it on first use. You may switch back and forth; each section's contents are concatenated in source order.

### Standard ELF64 sections

These names get their attributes automatically (checked with `readelf -S` on NASM 3.01 output):

| Section | Type | Flags | Default align | Holds |
|---|---|---|---|---|
| `.text` | progbits | alloc, exec | 16 | code |
| `.data` | progbits | alloc, write | 4 | initialised read-write data |
| `.rodata` | progbits | alloc | 4 | constants, strings |
| `.bss` | nobits | alloc, write | 4 | zero-initialised data (no file space) |
| `.tdata` | progbits | alloc, write, tls | 4 | thread-local initialised |
| `.tbss` | nobits | alloc, write, tls | 4 | thread-local zeroed |
| `.lrodata`, `.ldata`, `.lbss` | like `.rodata`/`.data`/`.bss` | | 4 | large-model data |
| `.init_array`, `.fini_array`, `.preinit_array` | init/fini arrays | alloc | 8 | constructor/destructor pointers |
| `.comment` | progbits | none | 1 | tool comments |
| any other name | progbits | alloc | 1 | — |

> [!note] `.text` is the starting section
> Before any `section` line, NASM assembles into `.text` (`__?SECT?__` starts as `[section .text]` for ELF).

### Section attributes

Add attributes after the name to make your own sections or override the defaults:

| Attribute | Meaning |
|---|---|
| `progbits` | has contents in the file (default for most) |
| `nobits` | no file contents, zero-filled at load (like `.bss`) |
| `note` | an ELF note section |
| `preinit_array`, `init_array`, `fini_array` | ELF array section types |
| `alloc` / `noalloc` | loaded into memory at run time, or not |
| `exec` / `noexec` | executable |
| `write` / `nowrite` | writable |
| `tls` / `notls` | thread-local |
| `align=N` | alignment, a power of two |
| `byte`, `word`, `dword`, `qword`, `pointer` | entry size (for `merge` and tables) |
| `merge` | linker may merge identical entries; needs an entry size or `strings` |
| `strings` | entries are NUL-terminated strings (sets the `S` flag) |

```nasm
section .myexec progbits alloc exec nowrite align=16   ; AX, align 16
section .other  nobits alloc write align=64            ; NOBITS WA, align 64
section .rodata.str merge strings                      ; AMS: duplicate strings merged
section .rodata.q   merge qword                        ; AM, entry size 8
```

`merge` alone fails: `` section attribute merge specified without an entry size or `strings' ``. An unknown attribute warns: `` unknown section attribute 'retain' ignored on declaration of section `.s1' [-w+other] ``.

Initialised data in a `nobits` section is dropped: `` attempt to initialize memory in BSS section `.s1': ignored [-w+other] ``.

## Symbol directives

| Directive | Effect | Example |
|---|---|---|
| `global name[:type] [size]` | export a symbol defined in this file | `global _start`, `global add2:function` |
| `extern name` | use a symbol defined elsewhere | `extern printf, nk_strlen` |
| `common name size[:align]` | a "common" variable merged by the linker | `common cbuf 64:16` |
| `static name` | keep a local symbol in the symbol table (for formats that drop it) | `static helper` |
| `required name` | like `extern`, but emitted even if unused, so the linker must find it | `required needed_sym` |

All of them accept comma-separated lists. `global` may come before or after the label. An `extern` that is never used is **not** put in the object file; `required` forces it.

ELF extensions for `global` (type, size, visibility) are covered in [[Output Format ELF64#Symbol types, sizes and visibility]]. Result of the example lines above, from `nm`:

```text
0000000000000040 C cbuf
0000000000000001 T fn
                 U needed_sym
0000000000000000 D obj
                 U printf
0000000000000003 t priv
```

## bits

```nasm
bits 64        ; also: use64, [bits 64], --bits 64 on the command line
```

Selects the instruction encoding mode. `-f elf64` starts in 64-bit mode (`__?BITS?__` is 64), so you never need it in nasmkit programs. `bits 32` and `bits 16` exist for boot code and 32-bit object files.

## default

```nasm
default rel          ; [label] is RIP-relative
default abs          ; [label] is absolute (NASM 3 warns if this is only implied)
default fs:rel       ; separate settings for fs:/gs: overrides (default fs:abs, gs:abs)
default bnd / nobnd  ; MPX bnd prefix on branches (obsolete hardware)
```

`__?DEFAULT?__` shows the current state; at the start of a file it is `abs,fs:abs,gs:abs,nobnd`, and after `default rel` it is `rel,fs:abs,gs:abs,nobnd`. [[syscalls.inc]] sets `default rel`. Details: [[Effective Addresses#default rel]].

## cpu

```nasm
cpu x64          ; reject instructions newer than the first x86-64 CPUs
cpu nehalem      ; allow up to SSE4.2, POPCNT
cpu all          ; back to the default: everything
```

An instruction the chosen level lacks fails: `error: no instruction for this cpu level`. Names accepted by NASM 3.01: `8086 186 286 386 486 586 pentium 686 ppro p2 p3 katmai p4 willamette prescott x64 x86-64 ia64 nehalem westmere sandybridge ivybridge any all default`, plus the flags `evex`, `noevex`, `vex`, `latevex`. Later CPUs have no name (`haswell`, `znver3` are `unknown CPU type or flag`). Use `cpu` to make sure a program runs on an older machine; it does not change encodings. See [[CPU Feature Detection]] for checking at run time.

## float

```nasm
float daz          ; denormals are zero when converting float constants
float nodaz        ; default
float near         ; rounding: near (default), up, down, zero
float default      ; nodaz, near
```

Affects only how NASM converts floating-point **constants** at assembly time; it does not touch the CPU's MXCSR. The current state is in `__?FLOAT?__`, `__?FLOAT_DAZ?__`, `__?FLOAT_ROUND?__`. See [[Floating-point Constants]].

## absolute

`absolute ADDR` switches to a pseudo-section that emits nothing: labels get values counting from `ADDR`, and only `resb`-family directives are allowed. It is how `struc` is implemented, and is useful to describe a layout:

```nasm
absolute 0
rec_id:     resd 1          ; 0
rec_flags:  resd 1          ; 4
rec_size:                   ; 8
section .text               ; leave absolute mode with any section directive
```

Inside, `__?SECT?__` is `[absolute 0]`. Prefer `struc` ([[Structures and Alignment]]): it names fields with a prefix and defines `_size` for you.

## align and alignb

```nasm
align 16              ; pad with NOPs to a multiple of 16
align 8, db 0         ; pad with zero bytes
alignb 32             ; in .bss: reserve space up to a multiple of 32
```

Both are standard macros:

- `align N[, filler]` emits `times (((N) - (($-$$) % (N))) % (N)) filler`, where the default filler is `nop` (byte `90`).
- `alignb N` reserves (`resb`) instead, for `nobits` sections.
- Both also raise the **section's** alignment to at least N (`sectalign`), so the padding stays valid after linking. Turn this off with `sectalign off`.

> [!warning] `align` in a data section pads with `90` bytes
> `align 16` after `db 1` in `.data` emits fifteen `90` (NOP) bytes, not zeros. That is harmless for padding but confusing in a hex dump and wrong inside a table you scan. Write `align 16, db 0` in data sections and `alignb` in `.bss`.

For aligning code with multi-byte NOPs, `%use smartalign` replaces `align` with a version that uses long NOPs (`alignmode generic`, `p6`, `k8`, `k7`, `nop`). See [[Include Files and Search Paths#Standard macro packages]].

More in [[Structures and Alignment]].

## warning

```nasm
[warning push]            ; save the current warning settings
[warning -zeroing]        ; turn one warning off
[warning +reloc-abs-dword]; turn one on
[warning error=label-orphan]
[warning pop]             ; restore
```

Works like `-w` on the command line, for a region of source. The standard `endstruc` and `alignb` macros use it to silence warnings in their own expansions. Warning names: [[NASM Warnings]].

## %pragma

`%pragma` passes options to a part of NASM. Examples that work in 3.01:

```nasm
%pragma limit rep 3                ; lower the %rep limit (error: `%rep' count 5 exceeds limit (currently 3))
%pragma list options +m            ; in the listing, show macro calls with their arguments
%pragma elf gprefix x_             ; prefix every global/extern name with x_ (like --gprefix)
```

An unknown pragma for a known facility warns only with `-w+pragma-unknown`: `unknown %pragma elf bogus`. `--pragma` on the command line runs one before the source. See [[NASM Command Line]].

## A complete example

```nasm
; sections.asm - [section] inside a macro, __SECT__, and absolute
%include "io.inc"

; say "text" - put the text in .rodata, come back, and write it
%macro say 1+
  [section .rodata]          ; primitive form: __SECT__ is NOT changed
  %%msg:  db %1
  %%len   equ $ - %%msg
  __SECT__                   ; back to whatever section the caller was in
  sys_write STDOUT, %%msg, %%len
%endmacro

; a record layout described with absolute (struc does this for you)
absolute 0
rec_id:     resd 1
rec_flags:  resd 1
rec_size:
section .text                ; leave absolute mode

global _start
_start:
        say "in .text", 10
        print_udec rec_flags     ; offset 4
        print_nl
        print_udec rec_size      ; 8
        print_nl
        sys_exit 0
```
```text
in .text
4
8
```

## See also
- [[Sections and Data]]
- [[Output Format ELF64]]
- [[Structures and Alignment]]
- [[Effective Addresses]]
- [[Standard Macros and Predefined Symbols]]
- [[Multi-line Macros]]
