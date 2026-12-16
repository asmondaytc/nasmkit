---
tags: [nasm, reference]
---
# Structures and Alignment

NASM has no data types, but it has `struc` to name the field offsets of a record, `istruc`/`at`/`iend` to lay out an initialised instance, and `align`/`alignb` to pad to a boundary. All five are standard macros built on `absolute`, `times` and the context stack.

## Declaring a structure: struc / endstruc

```nasm
struc Point
  .x: resd 1
  .y: resd 1
endstruc
```

This defines **constants**, not storage:

| Symbol | Value | Meaning |
|---|---|---|
| `Point` | 0 | the structure's starting offset |
| `Point.x` | 0 | offset of field `x` |
| `Point.y` | 4 | offset of field `y` |
| `Point_size` | 8 | total size in bytes |

- Field names start with `.` so they become local to the structure name: `Point.x`. Two structures may both have an `.x`.
- Field sizes are given with `resb`…`resz`. A field of another structure type: `.pos: resb Point_size`.
- `endstruc` defines `NAME_size`. Use it for allocation and for stepping through arrays.
- `struc NAME, OFFSET` starts the offsets at OFFSET instead of 0: after `struc Hdr, 16` / `.a: resq 1`, `Hdr.a` = 16 and `Hdr_size` = 8 (the size counts from the start offset).

How it works (from the NASM 3.01 standard macro set): `struc` pushes a context, switches to `[absolute 0]` and defines the label `Point`; `endstruc` defines `Point_size equ ($ - Point)`, pops the context, and returns to the previous section via `__?SECT?__`. So between `struc` and `endstruc` you are in an absolute section: only `resb`-family directives and labels are allowed, and `align` must be `alignb`.

Using the offsets:

```nasm
        mov     eax, [rbx + Point.y]          ; rbx points at a Point
        add     rbx, Point_size               ; next element of an array
        lea     rdi, [rbx + Item.name]        ; address of a field
```

### Alignment inside a structure

Fields are packed with no padding. To match a C struct, pad with `alignb`. Plain `align` tries to emit NOP instructions and fails once per padding byte with `error: attempt to assemble code in [ABSOLUTE] space`.

```nasm
struc Item
  .id:    resb 1
          alignb 8          ; 7 bytes of padding, like a C compiler adds
  .ptr:   resq 1            ; offset 8
  .pos:   resb Point_size   ; offset 16
  .name:  resb 13           ; offset 24
          alignb 8          ; pad the total size to a multiple of 8
endstruc                    ; Item_size = 40
```

Listing excerpt:

```text
     7 00000000 ??                        .id:    resb 1
     8 00000001 ??????????????                    alignb 8
     9 00000008 ????????????????          .ptr:   resq 1
    10 00000010 ????????????????          .pos:   resb Point_size
    11 00000018 <res Dh>                  .name:  resb 13
    12 00000025 ??????                            alignb 8
```

C's rule: each field is aligned to its own size (up to 8 on x86-64), and the whole struct to its largest field. NASM does none of that automatically.

## Instances: istruc / at / iend

```nasm
section .data
p1: istruc Point
      at .x, dd 3
      at .y, dd 4
    iend
```

- `istruc NAME` starts an instance at the current position.
- `at FIELD, data` pads with zeros up to the field's offset, then emits `data`. FIELD may be the short `.x` (NASM 3's `at` prepends the structure name when the field starts with `.`) or the full `Point.x`.
- `iend` pads with zeros up to `NAME_size`.
- Fields you skip are zero. Fields must be given **in order**; going backwards fails:

```text
su.asm:32: error: TIMES value -8 is negative
```

- `at` data longer than the field is not detected; it shifts later fields and then the next `at` fails the same way.

## A complete example

```nasm
; structs.asm - struc, istruc and an array of records
%include "io.inc"

struc Person
  .age:   resd 1
          alignb 8
  .name:  resq 1              ; pointer to a NUL-terminated name
endstruc                      ; defines Person_size = 16

section .rodata
cstr ada_name,   "Ada"
cstr linus_name, "Linus"

section .data
people:
    istruc Person
      at .age,  dd 36
      at .name, dq ada_name
    iend
    istruc Person
      at .age,  dd 54
      at .name, dq linus_name
    iend
N_PEOPLE equ ($ - people) / Person_size

section .text
global _start
_start:
        lea     rbx, [people]
        mov     r12d, N_PEOPLE
.next:  print_cstr qword [rbx + Person.name]
        print_lit " is "
        mov     eax, [rbx + Person.age]
        print_udec rax
        print_nl
        add     rbx, Person_size
        dec     r12d
        jnz     .next
        print_lit "Person_size = "
        print_udec Person_size
        print_nl
        sys_exit 0
```
```text
Ada is 36
Linus is 54
Person_size = 16
```

[[cstr]], [[print_cstr]], [[print_lit]], [[print_udec]] are nasmkit macros. rbx and r12 survive them ([[Clobbered Registers]]).

## nasmkit's own structure: NkReader

[[file.inc]] declares the buffered line reader used by [[reader_init]] and [[read_line]]:

```nasm
struc NkReader
  .fd:  resq 1
  .pos: resq 1          ; next unread byte in buf
  .len: resq 1          ; valid bytes in buf
  .eof: resq 1
  .buf: resb NK_READER_BUFSZ
endstruc
```

A program reserves one in `.bss` with the generated size:

```nasm
section .bss
rd:     resb NkReader_size
```

See [[Recipe - Read a File Line by Line]].

## Alignment of data and code

| Macro | Use in | Pads with | Example |
|---|---|---|---|
| `align N` | code | `nop` (`90`) bytes | `align 16` before a hot loop |
| `align N, db 0` | `.data`, `.rodata` | zero bytes | `align 8, db 0` before a qword table |
| `alignb N` | `.bss`, `struc`, `absolute` | reserved space | `alignb 64` before a cache-line buffer |

- N must be a power of two.
- Both macros also raise the section's own alignment (unless `sectalign off`), so the padding is still right after the linker places the section.
- `align` in a data section with no filler pads with `90` bytes (see [[Sections and Directives#align and alignb]]).
- Why align: [[MOVAPS]] / [[MOVDQA]] fault on a 16-byte operand that is not 16-aligned; misaligned 8-byte loads are legal but can cross cache lines. The stack has its own rule; see [[Stack Alignment]].

```nasm
section .data
        align 16, db 0
vec:    dd 1.0, 2.0, 3.0, 4.0        ; safe for movaps xmm0, [vec]

section .bss
        alignb 64
ring:   resb 4096
```

`%use smartalign` makes `align` in code use long multi-byte NOPs instead of a run of `90`s; see [[Include Files and Search Paths#Standard macro packages]].

## Under the hood

The NASM 3.01 definitions, from `nasm -Lb` (a listing that includes the built-in macros):

```nasm
%imacro struc 1-2.nolist 0
%push
%define %$strucname %1
[absolute %2]
%$strucname:
%endmacro

%imacro endstruc 0.nolist
%{$strucname}_size equ ($-%$strucname)
%pop
[warning push]
[warning -other]
__?SECT?__
[warning pop]
%endmacro

%imacro at 1-2+.nolist
%defstr %$member %1
%substr %$member1 %$member 1
%ifidn %$member1, '.'
times (%$strucname%1-%$strucname)-($-%$strucstart) db 0
%else
times (%1-%$strucname)-($-%$strucstart) db 0
%endif
%2
%endmacro
```

They use the [[Context Stack]], `%defstr` and `%substr` ([[Preprocessor String Functions]]), and `times` ([[Data Definition Pseudo-instructions#times]]).

## See also
- [[Sections and Directives]]
- [[Data Definition Pseudo-instructions]]
- [[Effective Addresses]]
- [[Sections and Data]]
- [[Stack Alignment]]
