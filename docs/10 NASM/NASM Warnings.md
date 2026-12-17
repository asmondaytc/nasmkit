---
tags: [nasm, reference, troubleshooting]
---
# NASM Warnings

Every warning class in NASM 3.01, its default, what triggers it and what to do. Then the error messages you are most likely to meet. All messages are quoted exactly as NASM 3.01 prints them. For nasmkit-specific problems see [[Troubleshooting]].

## How warnings work

A warning names its class at the end: `[-w+label-orphan]`. That name is what you pass to the options:

| Want | Command line | In the source |
|---|---|---|
| enable | `-w+NAME` or `-WNAME` | `[warning +NAME]` |
| disable | `-w-NAME` or `-Wno-NAME` | `[warning -NAME]` |
| make it an error | `-w+error=NAME` or `-Werror=NAME` | `[warning error=NAME]` |
| all warnings | `-w+all` / `-Wall` | |
| every warning an error | `-Werror` | |
| save / restore settings | | `[warning push]`, `[warning pop]` |

Names ending in a group prefix select the whole group: `-w-reloc` disables every `reloc-…` warning. A class shown as `[error]` below is an error by default; NASM marks the message `[-w+error=NAME]`, and you can demote it with `-w-error=NAME`.

The default for each class is shown by `nasm -h -w`.

## Catalogue

### Labels and numbers

| Class | Default | Message and meaning |
|---|---|---|
| `label-orphan` | on | `` label `foo' alone on a line without a colon might be in error ``: a word alone on a line, probably a typo for an instruction. Add a colon |
| `label-redef` | off | `` info: label `x' redefined to an identical value ``: harmless duplicate |
| `label-redef-late` | **error** | `` label `g' changed during code generation (offset 0x3b -> 0x2b) ``: a label's address changed in the final pass. Almost always a side effect of an earlier error on a line before it: fix the **first** error |
| `number-overflow` | on | `byte exceeds bounds`, `word exceeds bounds`, `dword exceeds bounds`, `signed dword exceeds bounds`, `numeric constant … does not fit in 64 bits`: the value was truncated. See [[Numbers Characters and Strings#Range checks when a value is stored]] |
| `number-deprecated-hex` | on | `$ prefix for hexadecimal is deprecated`: write `0x1F` instead of `$1F` |
| `forward` | on | forward reference may have unpredictable results |
| `phase` | off | phase error during stabilization: label values did not settle between passes |

### Addresses and relocations

| Class | Default | Message and meaning |
|---|---|---|
| `implicit-abs-deprecated` | on | `implicit DEFAULT ABS is deprecated`: a `[label]` operand with no `default rel`/`default abs` in force. Add `default rel` (nasmkit's layers do). See [[Effective Addresses#default rel]] |
| `ea-absolute` | on | `absolute address can not be RIP-relative`: a numeric address like `[0x1000]` under `default rel`. Write `[abs 0x1000]` |
| `ea-dispsize` | on | `displacement size ignored on absolute address`: e.g. `[qword table]` under `default rel` |
| `zext-reloc` | on | `32-bit segment relocation zero-extended from 16 bits`: relocation widened to fit the format |
| `reloc-abs-byte/word/dword/qword` | off | `32-bit absolute section-crossing relocation`: an absolute address of something in another section. Turn on `reloc-abs-dword` to find every place that would break in a PIE |
| `reloc-rel-byte/word/dword/qword` | off | `32-bit relative section-crossing relocation`: a RIP-relative reference to another section (normal) |
| `section-alignment-rounded` | on | section alignment rounded up |

### Data and sections

| Class | Default | Message and meaning |
|---|---|---|
| `db-empty` | on | `no operand for data declaration`: `db` with nothing after it |
| `zeroing` | on | `` uninitialized space declared in non-BSS section `.data': zeroing ``: `resb` or `?` in a section with contents. Move it to `.bss`, or write zeros |
| `float-overflow` | on | `overflow in floating-point constant`: the literal became infinity |
| `float-toolong` | on | `floating-point constant significand contains more than 52 digits` |
| `float-denorm` | off | `denormal floating-point constant` |
| `float-underflow` | off | `underflow in floating-point constant`: the literal became 0 |

### Instructions and prefixes

| Class | Default | Message and meaning |
|---|---|---|
| `ptr` | on | `` `ptr' is not a NASM keyword ``: MASM syntax. Remove `ptr` (or `%use masm`) |
| `regsize` | on | register size specification ignored |
| `prefix-lock-error` | on | `instruction is not lockable`: `lock` on an instruction without a memory destination |
| `prefix-lock-xchg` | on | superfluous LOCK prefix on XCHG instruction ([[XCHG]] with memory is always locked) |
| `prefix-opsize` | on | `invalid operand size prefix o16, must be o64` |
| `prefix-seg` | on | `es segment override will be ignored in 64-bit mode` |
| `prefix-badmode-o64` | **error** | o64 prefix invalid in 16/32-bit mode |
| `prefix-bnd`, `prefix-hle`, `prefix-hint-dropped`, `prefix-invalid` | on | invalid BND / HLE / branch-hint / other prefix |
| `obsolete-removed` | on | `instruction obsolete and removed from the target CPU` (e.g. `loadall`) |
| `obsolete-nop` | on | instruction obsolete and is a no-op on the target CPU |
| `obsolete-valid` | on | instruction obsolete but valid on the target CPU |

### Preprocessor

| Class | Default | Message and meaning |
|---|---|---|
| `user` | on | your own `%warning` lines |
| `pp-macro-params-multi` | on | `` multi-line macro `m' exists, but not taking 1 parameter ``: wrong argument count. Count the commas; group with braces ([[Multi-line Macros#Grouping with braces]]) |
| `pp-macro-params-single` | on | `` single-line macro `f' exists, but not taking 2 parameters `` |
| `pp-macro-params-legacy` | on | `` dropping trailing empty parameter in call to multi-line macro `d' ``: a trailing comma |
| `pp-macro-redef-multi` | on | `` redefining multi-line macro `twice' `` |
| `pp-macro-defaults` | on | `` too many default macro parameters in macro `dm' `` |
| `pp-macro-def-case-single` | on | `` case insensitive definition of macro `K' will shadow sensitive macro `k' `` |
| `pp-macro-def-param-single` | **error** | `` macro `g' defined both with and without parameters `` |
| `pp-macro-def-greedy-single` | on | single-line macro greedy-parameter problem |
| `pp-else-else`, `pp-else-elif` | on | `` `%else' after `%else', ignoring content ``, `` `%elif' after `%else', ignoring content `` |
| `pp-empty-braces` | on | `empty %{} construct expands to the % operator` |
| `pp-environment` | on | `` nonexistent environment variable `NOPE_VAR' `` from `%!NOPE_VAR` |
| `pp-open-string` | on | `` unterminated string (missing `"') `` |
| `pp-open-braces`, `pp-open-brackets` | on | unterminated `%{…}` / `%[…]` |
| `pp-rep-negative` | on | `` negative `%rep' count: -1 `` |
| `pp-sel-range` | on | `%sel()` argument out of range |
| `pp-trailing` | on | `` trailing garbage after `%ifusable' ignored `` |
| `directive-garbage-eol` | **error** | garbage after a directive |

### Pragmas and other

| Class | Default | Meaning |
|---|---|---|
| `pragma-unknown` | off | `unknown %pragma elf bogus` |
| `pragma-bad`, `pragma-empty`, `pragma-na` | off | malformed, empty, or not applicable `%pragma` |
| `unknown-warning` | off | `unknown warning name: nosuch`: a typo in `-w` |
| `warn-stack-empty` | on | `warning stack empty`: `[warning pop]` without a push |
| `other` | on | everything without its own class, e.g. `unknown section attribute 'junk' ignored…`, `indirect address displacements cannot be RIP-relative`, `attempt to initialize memory in BSS section…`, `ilog2 argument is not a power of two` |

## Recommended settings

- nkbuild uses NASM's defaults, plus `-w+error=number-overflow` and `-w+error=pp-macro-params-multi`: a value too big for its field and a macro called with the wrong number of arguments stop the build ([[NASM Command Line#The command nkbuild runs]]).
- When preparing code for PIE or a shared library, assemble once with `-w+reloc-abs-dword -w+reloc-abs-qword` to list every absolute address.
- `-w+all` is noisy (every `reloc-rel-dword` on ordinary RIP-relative code) but worth a look once.
- In CI, `-Werror` keeps warnings from piling up.

## Common errors

These are errors, not warnings, but they are the messages you will see most:

| Message | Typical cause and fix |
|---|---|
| `` symbol `nowhere' not defined `` | typo, missing `extern`, or a local label used outside its scope ([[Labels and Symbols#Local labels]]) |
| `` label `foo' inconsistently redefined `` | same label defined twice; in a macro use `%%foo`, in `%rep` build the name with `%[i]` |
| `invalid combination of opcode and operands` | no such form: `mov [rax], [rbx]` (two memory operands), `mov eax, rbx` (size mismatch), `pop 5`, a missing operand |
| `` instruction expected, found `movx eax' `` | misspelled mnemonic or a macro that was not included |
| `` label, instruction or prefix expected at start of line, found `word' `` | a reserved word used as a label; rename or prefix with `$` |
| `invalid 64-bit effective address` | scale not 1/2/4/8, `rsp` as index ([[Effective Addresses]]) |
| `invalid effective address: too many registers` | `[rbx+rcx+rdx]`: at most a base and an index |
| `cannot use high byte register in this instruction` | `ah`/`bh`/`ch`/`dh` together with a REX register such as `r8b` or `sil` |
| `{nf} required for this instruction` | NASM 3.01's (misleading) message for `shl eax, ebx`: a shift count must be an immediate or `cl` ([[SHL]]) |
| `instruction not valid with 32-bit operand size` | `push eax`, `push dword 5`: 64-bit mode pushes 64 bits |
| `instruction not supported in 16-bit mode` | assembled without `-f elf64` (the default is `bin`, 16-bit) |
| `short jump is out of range` | `jmp short` to a label more than 127 bytes away; drop `short` |
| `non-constant argument supplied to TIMES` | `times` count uses a label defined later |
| `TIMES value -8 is negative` | `istruc` fields out of order, or data longer than the space for it |
| `expression is not simple or relocatable` | `label * 2`, or a difference of labels in different sections |
| `no instruction for this cpu level` | the instruction is newer than the `cpu` setting |
| `` unable to open include file `x.inc': No such file or directory `` | missing `-I`; see [[Include Files and Search Paths#Where NASM looks]] |
| `` `%endif': no matching `%if' `` / `` fatal: expected `%endif' before end of file `` | unbalanced conditionals |
| `` end of file while still defining macro `x' `` | missing `%endmacro`. NASM 3.01 then also prints `panic: … assertion m->refcnt == 0 failed in free_mmacro` (a NASM bug; fixing the `%endmacro` fixes both) |
| `expression syntax error` | an empty or malformed expression: `%if` on an empty macro, `mov eax, 1.5`, `db` of an unquoted path |

## See also
- [[NASM Command Line#Warnings and errors]]
- [[Sections and Directives#warning]]
- [[Troubleshooting]]
- [[Listing Files and Preprocessor Output]]: the listing shows each warning under its line
