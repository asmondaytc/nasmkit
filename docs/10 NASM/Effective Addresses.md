---
tags: [nasm, reference]
---
# Effective Addresses

An **effective address** is a memory operand: anything in square brackets. This note covers every form x86-64 allows, how NASM encodes them, RIP-relative versus absolute addressing (`default rel`, `rel`, `abs`), operand-size and displacement-size keywords, and `strict`. For the CPU's view of addressing, see [[Addressing Modes]].

## The general form

```text
[ base + index*scale + displacement ]
```

| Part | May be | Notes |
|---|---|---|
| base | any 64-bit general register: `rax` … `r15`, `rsp`, `rbp` | or `rip` (written via `rel`, see below) |
| index | any 64-bit general register **except `rsp`** | |
| scale | 1, 2, 4 or 8 | multiplies the index |
| displacement | a constant or a label, signed 32 bits | 8-bit form used automatically when it fits |

Every part is optional, and the order inside the brackets does not matter: `[8 + rbx + 4*rcx]` is `[rbx + rcx*4 + 8]`. Subtraction works for the displacement: `[rbx - 8]`.

```nasm
        mov rax, [rbx]                  ; 48 8B 03
        mov rax, [rbx + 8]              ; 48 8B 43 08            disp8
        mov rax, [rbx + 0x1000]         ; 48 8B 83 00 10 00 00   disp32
        mov rax, [rbx + rcx*8]          ; 48 8B 04 CB
        mov rax, [rbx + rcx*8 + 16]     ; 48 8B 44 CB 10
        mov rax, [rcx*8 + 16]           ; 48 8B 04 CD 10 00 00 00  (no base: always disp32)
        mov rax, [rbx - 8]              ; 48 8B 43 F8
        mov rax, [eax]                  ; 67 48 8B 00            32-bit address: 67h prefix
```

(Bytes from `nasm -l`; see [[Listing Files and Preprocessor Output]].)

### NASM rewrites some forms for you

| You write | NASM encodes | Why |
|---|---|---|
| `[rcx*2]` | `[rcx + rcx*1]` | shorter than `[rcx*2 + disp32 0]` |
| `[rcx*3]` | `[rcx + rcx*2]` | scale 3, 5 and 9 are not real scales |
| `[rcx*5 + 4]` | `[rcx + rcx*4 + 4]` | |
| `[rcx*9]` | `[rcx + rcx*8]` | |
| `[nosplit rcx*2]` | `[rcx*2 + 0]` | `nosplit` keeps the scaled form |
| `[rbp]`, `[r13]` | `[rbp + 0]` (disp8 0) | the encoding without displacement means something else for these registers |
| `[rsp]`, `[r12]` | uses a SIB byte | the plain encoding for these means "SIB follows" |

`[rcx*6]` or `[rax*7]` cannot be encoded and give `invalid 64-bit effective address`. `rsp` cannot be an index (`[r8 + rsp*2]` is the same error). Mixing 32- and 64-bit registers (`[ebx + ecx*3]` in 64-bit code with a bad scale) gives `invalid 32-bit effective address`.

## RIP-relative and absolute addresses

A label alone in brackets, `[counter]`, can be encoded two ways in 64-bit mode:

| Encoding | Bytes for `mov rax, [table]` | Address is | Works in PIE / shared libs |
|---|---|---|---|
| **RIP-relative** | `48 8B 05 (rel32)` | `rip + disp32` | yes |
| **absolute** | `48 8B 04 25 [abs32]` | sign-extended disp32 | no: the address must be below 2 GiB |

RIP-relative is shorter and position-independent, so it is the right default.

### default rel

```nasm
default rel        ; [label] means [rel label] from here on
default abs        ; [label] means [abs label]
```

[[syscalls.inc]] (and so every nasmkit program) sets `default rel`. Without it, NASM 3 uses absolute addressing and warns on every such operand:

```text
w.asm:4: warning: implicit DEFAULT ABS is deprecated [-w+implicit-abs-deprecated]
```

Write `default rel` near the top of every file that does not include a nasmkit layer. If you really want absolute addressing, say `default abs` explicitly and the warning goes away.

### `rel` and `abs` per operand

```nasm
        mov rax, [rel table]     ; 48 8B 05 (00000000)      RIP-relative
        mov rax, [abs table]     ; 48 8B 04 25 [00000000]   absolute
```

### What RIP-relative cannot do

RIP-relative addressing has no base or index register. When you add one, NASM falls back to absolute, even under `default rel`:

```nasm
default rel
        mov rax, [table + rcx*8]      ; absolute disp32: 48 8B 04 CD [00000000]
        mov rax, [rel table + rcx*8]  ; same, plus a warning:
```
```text
ea2.asm:7: warning: indirect address displacements cannot be RIP-relative [-w+other]
```

A plain number is never RIP-relative. Under `default rel`, `mov rax, [0x1000]` warns `absolute address can not be RIP-relative [-w+ea-absolute]`; write `[abs 0x1000]` to say you mean it.

The absolute forms only link when the program is **not** position-independent, which is how nasmkit links (`ld`, or `gcc -no-pie`; see [[Building with nkbuild#Linking rules]]). In a PIE they fail at link time; see [[Output Format ELF64#PIE and non-PIE]]. The portable pattern is to load the address into a register first:

```nasm
        lea     rbx, [table]              ; RIP-relative under default rel
        mov     rax, [rbx + rcx*8]
```

### A complete example

```nasm
; ea.asm - three ways to walk an array of qwords
%include "io.inc"                 ; brings in syscalls.inc, which sets default rel

section .data
table:  dq 10, 20, 30, 40
COUNT   equ ($ - table) / 8

section .text
global _start
_start:
        ; 1. label + index*scale: absolute disp32 (fine in nasmkit's non-PIE builds)
        xor     eax, eax
        xor     ecx, ecx
.sum1:  add     rax, [table + rcx*8]
        inc     ecx
        cmp     ecx, COUNT
        jb      .sum1
        print_udec rax
        print_nl

        ; 2. base register from lea (RIP-relative): works in PIE too
        lea     rbx, [table]
        xor     eax, eax
        xor     ecx, ecx
.sum2:  add     rax, [rbx + rcx*8]
        inc     ecx
        cmp     ecx, COUNT
        jb      .sum2
        print_udec rax
        print_nl

        ; 3. moving pointer, displacement picks a field
        lea     rbx, [table]
        mov     rax, [rbx + 3*8]          ; table[3]
        print_udec rax
        print_nl
        sys_exit 0
```
```text
100
100
40
```

## Size and strict

### Operand size: `byte`, `word`, `dword`, `qword`…

Outside the brackets, a size keyword says how big the memory operand is:

| Keyword | Bytes | Typical use |
|---|---|---|
| `byte` | 1 | `mov byte [rdi], 0` |
| `word` | 2 | `mov word [rdi], 0x0A0D` |
| `dword` | 4 | `inc dword [count]` |
| `qword` | 8 | `push qword [fd]` |
| `tword` | 10 | `fld tword [x]` (x87 extended) |
| `oword` / `xmmword` | 16 | `movdqa xmm0, oword [v]` (rarely needed) |
| `yword` / `ymmword` | 32 | AVX |
| `zword` / `zmmword` | 64 | AVX-512 |

A register operand fixes the size, so `mov [rdi], al` needs no keyword. When nothing fixes it, **always** write one: NASM 3.01 does not reject `inc [rax]`, it silently picks a size (see [[NASM Syntax Basics#Always give a size when no register fixes it]]).

The keywords are `byte`, not `byte ptr`: NASM has no `ptr` (it warns and then fails with `` symbol `ptr' not defined ``).

### Displacement size: inside the brackets

A size keyword **inside** the brackets sets the size of the displacement field, not of the operand:

```nasm
        mov rax, [byte rbx + 0]   ; 48 8B 43 00             force a disp8 of 0
        mov rax, [dword rbx + 8]  ; 48 8B 83 08 00 00 00    force a disp32
        mov rax, [abs qword table]; 48 A1 [8-byte address]  64-bit absolute (moffs) form
```

The `qword` displacement form (`moffs64`) exists only for `mov` between `al`/`ax`/`eax`/`rax` and memory. `[qword table]` without `abs` under `default rel` is ignored with `displacement size ignored on absolute address [-w+ea-dispsize]`.

### `strict`

NASM's optimiser (`-Ox`, the default) picks the shortest encoding. `strict` stops it for one operand:

```nasm
        add eax, 1                    ; 83 C0 01            imm8
        add eax, strict dword 1       ; 05 01 00 00 00      imm32 kept
        mov rax, 5                    ; B8 05 00 00 00      shortened to mov eax, 5
        mov rax, strict qword 5       ; 48 B8 05 00 ... 00  full 10-byte form
        push strict qword 500         ; 68 F4 01 00 00
```

Use it when code size must not change between passes, or for patchable code.

## Segment overrides

Only `fs` and `gs` matter in 64-bit mode; Linux uses `fs` for thread-local storage (the stack-protector canary lives at `fs:0x28`):

```nasm
        mov rax, [fs:0x28]        ; 64 48 8B 04 25 28 00 00 00
```

## `lea`: computing an address without reading memory

[[LEA]] takes an effective address and puts the **address** in a register. It is also a three-operand add-and-scale:

```nasm
        lea rsi, [table]              ; address of table (RIP-relative)
        lea rax, [rbx + rbx*4]        ; rax = rbx * 5
        lea rdx, [rax + rcx*8 + 16]   ; no flags changed
```

## Pitfalls

- `mov rax, table` loads the **address**; `mov rax, [table]` loads the **value**. See [[GAS vs NASM Syntax]].
- Brackets around a register are a memory access: `mov rax, [rsi]` reads memory, `mov rax, rsi` copies the register.
- `rsp`-relative operands are fine in your own code, but not as nasmkit macro arguments: the macro pushes move `rsp`. See [[How Macro Arguments Are Passed]].
- `[label + reg]` is absolute (needs non-PIE). Prefer `lea` into a register when you might build PIE or a shared library.

## See also
- [[Addressing Modes]]: the instruction-set view
- [[MOV]], [[LEA]]
- [[Operand Sizes and Zero Extension]]
- [[Expressions and Operators]]
- [[Structures and Alignment]]: field offsets as displacements
- [[Output Format ELF64]]
