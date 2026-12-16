---
tags: [nasm, reference, linking]
---
# Output Format ELF64

`nasm -f elf64` writes a 64-bit ELF relocatable object (`.o`) for Linux. This note covers what is specific to that format: section defaults, symbol types, sizes and visibility, weak symbols, the special `wrt` symbols for position-independent code, and why nasmkit links its programs as non-PIE executables.

## Sections

The standard names `.text`, `.data`, `.rodata`, `.bss`, `.tdata`, `.tbss` and others get the right type and flags automatically; any other name becomes a read-only, non-executable `progbits` section unless you give attributes. The full table and the attribute keywords (`progbits`, `nobits`, `alloc`, `exec`, `write`, `tls`, `align=`, `merge`, `strings`…) are in [[Sections and Directives#section]].

The linker groups sections into segments with permissions: code (`r-x`), read-only data (`r--`), data and bss (`rw-`). Writing into `.rodata` or `.text` at run time crashes with SIGSEGV.

## Symbol types, sizes and visibility

`global` (and `extern`, `common`) take ELF extensions after a colon:

```nasm
global f1:function                    ; STT_FUNC
global d1:data                        ; STT_OBJECT  (:object is the same)
global n1:notype                      ; STT_NOTYPE (the default)
global s1:data (s1_end - s1)          ; with a size: 24
global h1:function hidden             ; visibility
global i1:function internal
global p1:function protected
global w1:function weak               ; weak definition
extern ew:weak                        ; weak reference: 0 if nobody defines it
```

`readelf -s` of the result:

```text
0 FUNC GLOBAL DEFAULT f1
0 FUNC GLOBAL HIDDEN h1
0 FUNC GLOBAL INTERNAL i1
0 FUNC GLOBAL PROTECTED p1
0 FUNC WEAK DEFAULT w1
0 NOTYPE GLOBAL DEFAULT n1
0 OBJECT GLOBAL DEFAULT d1
24 OBJECT GLOBAL DEFAULT s1
0 NOTYPE WEAK DEFAULT ew
```

| Extension | Effect |
|---|---|
| `:function` | marks code; gdb, `perf` and `objdump` treat it as a function |
| `:data`, `:object` | marks a variable |
| `(expr)` after the type | the symbol's size; `readelf`, gdb and valgrind use it |
| `default` / `hidden` / `internal` / `protected` | visibility: `hidden` keeps the symbol out of a shared library's export table |
| `weak` | a definition that another strong one may override, or (with `extern`) a reference that may stay undefined |

For a function size, put a label at the end: `global add2:function (add2.end - add2)` with `.end:` after the `ret`.

Symbols that are not `global` are local (`nm` shows lower-case letters). Local labels (`.loop`) and `..@` labels are kept in the symbol table too, which is why debuggers can show them ([[Labels and Symbols]]).

`common name size:align` creates a common symbol (`C` in `nm`) that the linker merges and places in `.bss`.

## Relocations

Anything whose value depends on where the linker puts it becomes a relocation. The listing marks them ([[Listing Files and Preprocessor Output#Reading a listing]]): `(…)` relative, `[…]` absolute. The common ones from NASM's ELF64 output:

| Source | Relocation | Needs |
|---|---|---|
| `mov eax, [count]` under `default rel`, `lea rsi, [msg]` | `R_X86_64_PC32` | nothing: position-independent |
| `call func` (same file or static library) | `R_X86_64_PC32` | position-independent within the executable |
| `call printf wrt ..plt` | `R_X86_64_PLT32` | PIE-safe call into a shared library |
| `mov rax, [rel stdout wrt ..got]` | `R_X86_64_GOTPCREL` | PIE-safe access to a variable in a shared library |
| `push msg`, `[table + rcx*8]` | `R_X86_64_32S` | the address must fit in 32 bits: **non-PIE only** |
| `dq msg` | `R_X86_64_64` | works anywhere (a dynamic relocation in a PIE's data) |
| `mov rdi, msg` | `R_X86_64_64` (10-byte `mov`) | links as PIE, but patches code at load time: `warning: creating DT_TEXTREL in a PIE` |

### Special symbols for wrt

| Form (NASM 3.01, ELF64) | Relocation | Use |
|---|---|---|
| `call f wrt ..plt` | `R_X86_64_PLT32` | call through the PLT |
| `[rel v wrt ..got]` | `R_X86_64_GOTPCREL` | load v's address from the GOT, RIP-relative |
| `[v wrt ..got]` (absolute) | `R_X86_64_GOT32` | GOT offset; rarely what you want |
| `[rel v wrt ..gotpc]` | `R_X86_64_GOTPCREL` | same as `..got` with `rel` in tests |
| `dq v wrt ..gotoff` | `R_X86_64_GOTOFF64` | offset from the GOT base |
| `dq v wrt ..sym` | `R_X86_64_64` | refer to the symbol itself, not its section |
| `[rel v wrt ..gottpoff]` | `R_X86_64_GOTTPOFF` | thread-local storage, initial-exec model |

> [!warning] `..gotpcrel` does not exist in NASM 3.01
> Older documentation writes `mov rax, [rel stdout wrt ..gotpcrel]`. NASM 3.01 rejects it: `` error: symbol `..gotpcrel' not defined ``. Write `[rel stdout wrt ..got]`, which produces `R_X86_64_GOTPCREL`. `[fs:foo wrt ..tlsie]` is also rejected for ELF64: `ELF format does not support this use of WRT`.

## Position-independent code

A **PIE** (position-independent executable) can be loaded at any address; it is what `gcc` builds by default on Debian. In a PIE every reference must be relative to `rip` or go through the GOT/PLT. A **non-PIE** executable is loaded at a fixed address (`0x400000` region), so 32-bit absolute addresses work.

A PIE-correct program that calls C:

```nasm
default rel
extern printf, stdout, exit
section .rodata
fmt: db "via GOT: %p", 10, 0
section .text
global main:function
main:
        sub rsp, 8
        mov rax, [rel stdout wrt ..got]    ; address of the stdout variable, from the GOT
        mov rsi, [rax]                     ; the FILE* itself
        lea rdi, [fmt]                     ; RIP-relative
        xor eax, eax
        call printf wrt ..plt
        xor edi, edi
        call exit wrt ..plt
```
```sh
nasm -f elf64 got.asm -o got.o && gcc got.o -o got && ./got
```
```text
via GOT: 0x7f...
```

(The pointer differs on every run because of address randomisation.) `file got` reports `ELF 64-bit LSB pie executable`.

What goes wrong without the PIE forms, linked with plain `gcc` (PIE):

`call printf` (no `wrt ..plt`):

```text
/usr/bin/x86_64-linux-gnu-ld.bfd: got.o: warning: relocation against `printf@@GLIBC_2.2.5' in read-only section `.text'
/usr/bin/x86_64-linux-gnu-ld.bfd: got.o: relocation R_X86_64_PC32 against symbol `printf@@GLIBC_2.2.5' can not be used when making a PIE object; recompile with -fPIE
```

`push fmt` (an absolute address as an immediate):

```text
/usr/bin/x86_64-linux-gnu-ld.bfd: nopie.o: relocation R_X86_64_32S against `.rodata' can not be used when making a PIE object; recompile with -fPIE
```

## PIE and non-PIE

nasmkit links every program **non-PIE**: `ld` for `_start` programs (static, `Type: EXEC`, entry `0x401000`), and `gcc -no-pie` for programs with `main` ([[Building with nkbuild#Linking rules]]). The reason is the macro design: arguments travel through `push`, and `push label` needs a 32-bit absolute address. With non-PIE linking you can write

```nasm
        sys_write STDOUT, msg, msg_len       ; push msg
        ccall printf, fmt, rax               ; push fmt
        mov rax, [table + rcx*8]             ; absolute disp32
```

and never think about `wrt ..plt`, `..got` or `lea` first. The cost: no address randomisation for the executable itself, and the code cannot go into a shared library. See [[How Macro Arguments Are Passed#Labels and non-PIE linking]].

If you write a shared library or need PIE:

- keep `default rel` (nasmkit's [[syscalls.inc]] sets it);
- load addresses with `lea reg, [label]`, never `mov reg, label` or `push label`;
- call external functions with `call f wrt ..plt`;
- access external variables through `[rel v wrt ..got]`;
- avoid `[label + reg]` forms; use `lea` into a base register ([[Effective Addresses#What RIP-relative cannot do]]).

## Debug information

`-g -F dwarf` (or `-gdwarf`) adds `.debug_*` sections (ten of them for a small file) with line numbers and symbol information; gdb reads them (edb uses the symbols only). `stabs` is the older alternative. See [[Debugging with edb and gdb]] and [[Debug Info and .nolist Macros]].

## The stack note

GCC adds an empty `.note.GNU-stack` section to its objects to say "this code does not need an executable stack". NASM 3.01 objects do not have it, but with this machine's binutils the linked programs still got a non-executable stack (`GNU_STACK … RW`) and no warning. If an older or stricter linker warns about an executable stack, add:

```nasm
section .note.GNU-stack noalloc noexec nowrite progbits
```

## Inspecting objects

| Command | Shows |
|---|---|
| `nm prog.o` | symbols: `T` global code, `t` local code, `D`/`d` data, `R`/`r` read-only, `B`/`b` bss, `U` undefined, `C` common, `A`/`a` absolute |
| `readelf -sW prog.o` | symbols with type, size, binding, visibility |
| `readelf -SW prog.o` | sections with flags and alignment |
| `readelf -rW prog.o` | relocations |
| `objdump -d -M intel -r prog.o` | disassembly with relocations, Intel syntax |
| `file prog` | executable type: `executable` (non-PIE) or `pie executable` |

## See also
- [[Sections and Directives]]
- [[Effective Addresses]]
- [[Building with nkbuild]]
- [[Program Entry - _start vs main]]
- [[Recipe - Call Any C Function]]
- [[NASM Command Line]]
