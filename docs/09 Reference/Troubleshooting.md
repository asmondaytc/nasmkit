---
tags: [reference, troubleshooting]
---
# Troubleshooting

Real error messages, what causes them, and how to fix them. Every message below was produced with NASM 3.01, GNU ld 2.47 and gcc 16 by actually making the mistake. Paths are shortened to `/home/you/asm/`.

Search this page (Ctrl+F) for a few words of your message. Assembler messages have the form `FILE:LINE: error: ...` or `FILE:LINE: warning: ...`; linker messages mention `ld` or `collect2`.

## Quick index

| Message or symptom | Section |
|---|---|
| `label 'x' inconsistently redefined` | [[#label inconsistently redefined]] |
| `symbol 'x' not defined` | [[#symbol not defined]] |
| `label 'x' changed during code generation` | [[#label changed during code generation]] |
| `instruction expected, found '...'` | [[#instruction expected]] |
| `expecting floating-point number`, `ccallf: double argument ... must be a literal with a decimal point` | [[#expecting floating-point number]] |
| a memory write changes only one byte; "operation size not specified" | [[#Unsized memory operands (operation size not specified)]] |
| `instruction not valid with 32-bit operand size`, `invalid operand sizes for instruction` | [[#Operand size errors in macro arguments]] |
| `signed dword exceeds bounds` | [[#signed dword exceeds bounds]] |
| `label, instruction or prefix expected at start of line, found 'word'` | [[#word, byte and other reserved words as labels]] |
| `implicit DEFAULT ABS is deprecated` | [[#implicit DEFAULT ABS is deprecated]] |
| `undefined reference to 'printf'` (or any function) | [[#undefined reference to ... at link time]] |
| `multiple definition of '_start'` | [[#multiple definition of _start]] |
| `cannot find entry symbol _start` | [[#cannot find entry symbol _start]] |
| `relocation R_X86_64_32S ... can not be used when making a PIE object` | [[#relocation R_X86_64_32S ... can not be used when making a PIE object]] |
| `Package 'x' not found` | [[#pkg-config cannot find a package]] |
| `*** crash: SIGSEGV ...` and a list of lines | [[#Reading a crash report]] |
| segfault at the end of the program | [[#Segfault at the end of _start]] |
| segfault inside `printf`, GTK, SDL... | [[#Segfault inside a C function]] |
| a number prints wrong after `print_lit` | [[#Wrong value after a macro (rax clobbered)]] |
| garbage after the text you wrote | [[#Garbage after print_lit (rdx clobbered)]] |
| `Unknown error` from `eprint_errno` | [[#eprint_errno prints Unknown error]] |
| `macro argument ... uses rsp` | [[#rsp-relative macro arguments]] |
| `fatal: condition ... needs a size`, `put spaces around the operator`, `use == to compare`, `.endif without a matching .if`, `unclosed .while before endproc`, `proc inside a proc`… | [[#proc and control-flow errors]] |
| `rbx` or `r12`–`r15` changed after `invoke` | [[#Wrong values in rbx or r12–r15 after invoke returns]] |
| `printf` output appears late or out of order | [[#printf output out of order or missing]] |
| `cannot open display`, `No available video device` | [[#No display]] |
| gdb: `No source file named prog.asm.` | [[#gdb does not know the source file]] |
| edb/gdb: `ptrace: Operation not permitted` | [[#edb or gdb cannot attach (ptrace)]] |
| Lite XL: `Using CommandView:enter in a deprecated way` | [[#Lite XL deprecation warnings (CommandView)]] |

---

## Assembler errors

### label inconsistently redefined

```text
/home/you/asm/dup.asm:7: error: label `loop1' inconsistently redefined
/home/you/asm/dup.asm:5: info: label `loop1' originally defined here
```

**Cause:** the same label is defined twice. Common ways to get there:

- copying a block of code with its label;
- two [[cstr]] lines with the same name (`cstr msg, "a"` then `cstr msg, "b"`): the message points at the second `cstr`;
- a label with the same name as an `equ` constant, including the `NAME_len` that `cstr NAME` defines for you;
- a local label (`.loop`) defined twice under the same parent label (the last ordinary label before it).

**Fix:** rename one of them. Use local labels (`.loop`) inside functions so that each function has its own namespace.

### symbol not defined

```text
/home/you/asm/undef.asm:5: error: symbol `mesage' not defined
```

**Cause:** a misspelt label or constant; a constant from an include file you did not include; a C function used without `extern`; or a local label looked up under the wrong parent, because an ordinary label came between the jump and the local label (see the next section).

**Fix:** check the spelling; `%include` the layer that defines the constant (constants are listed in the `05 Constants` notes, e.g. [[File and IO Constants]]); add `extern name` for C functions; keep ordinary labels out of the middle of a function.

### label changed during code generation

```text
/home/you/asm/local3.asm:5: error: symbol `_start.done' not defined
/home/you/asm/local3.asm:9: error: label `msg.done' changed during code generation (offset 0x2 -> 0x0) [-w+error=label-redef-late]
```

from

<!-- doccheck: fails -->
```nasm
_start:
    jmp .done
section .rodata
msg: db "x"                     ; an ordinary label in the middle of the function
section .text
.done:
    sys_exit 0
```

**Cause:** a local label belongs to the last ordinary label before it. The `jmp .done` is under `_start`, so it means `_start.done`; but the `.done:` line comes after `msg:`, so it defines `msg.done`. NASM assembles in several passes, and a label whose value or section differs between passes produces this error. The first message is the real problem; the second is a consequence. An ordinary code label in between (`helper:`) gives the same pair of messages.

**Fix:** do not put an ordinary label between a local label and its uses. For a string in the middle of code use [[cstr]], which defines its name with `equ` and does not affect local labels (see [[Sections and Data#cstr in the middle of code and local labels]]). If you see this message with no label in between, look for a label defined inside a conditional (`%if`) or a macro that expands differently between passes.

### instruction expected

NASM did not recognise the first word as an instruction or a macro. [[Building with nkbuild|nkbuild]] passes NASM's messages through `tools/nkerrors`, which says which of the usual causes it is:

```text
/home/you/asm/argc2.asm:6: error: instruction expected, found `print_udecc rax' - no instruction or nasmkit macro `print_udecc`: did you mean `print_udec` or `eprint_udec` or `print_sdec`?
/home/you/asm/noinc.asm:4: error: instruction expected, found `sys_exit 0' - `sys_exit` is a nasmkit macro from syscalls.inc: is %include "syscalls.inc" missing?
```

**Cause:** a misspelt name, or the include file that defines the macro is missing (`sys_exit` without `%include "syscalls.inc"`, `print_udec` with only `syscalls.inc` instead of `io.inc`).

A **wrong number of arguments** is an error too (nkbuild makes NASM's warning `pp-macro-params-multi` one), shown with the macro's syntax:

```text
/home/you/asm/argc2.asm:5: error: `sys_write` takes 3 arguments, not 2:  sys_write FD, BUF, COUNT  (nk doc sys_write)
```

(Plain NASM, without nkbuild, says `warning: multi-line macro `sys_write' exists, but not taking 2 parameters` and `error: instruction expected, found `sys_write 1'`; a macro called with no arguments at all only gets `warning: label `vec_push' alone on a line without a colon might be in error` and does nothing.)

**Fix:** check the spelling and the `%include`; check the argument count in the macro's note (the **Syntax** section). [[ccall]] takes at most six arguments; for more, see [[Stack Alignment#Writing a call by hand]]. Optional arguments have defaults: [[sys_open]] takes 2 or 3, [[print_hex]] 1 or 2.

### expecting floating-point number

```text
/home/you/asm/float.asm:6: error: expecting floating-point number
```

from `ccallf sqrt, {}, {2}` or `ccallf sqrt, {}, {[x]}`.

**Cause:** [[ccallf]] turns each double argument that is not an `xmm` register or a sized memory operand into a 64-bit floating-point constant. `2` is an integer, and `[x]` (without `qword`) is not recognised as memory. The same error comes from `__?float64?__(2)`.

A bare label in the double group gets its own message, because it would otherwise pass the label's **address** as the double:

```text
/home/you/asm/bare.asm:9: error: ccallf: double argument price must be a literal with a decimal point, an xmm register or qword [memory]
```

from `ccallf printf, {fmt}, {price}` where `price: dq 1.5`.

**Fix:** write literals with a decimal point (`2.0`, `-0.5`, `1e3`), memory as `qword [x]` (`qword [price]`), or pass an `xmm` register. See [[Doubles and SSE Registers]].

### Unsized memory operands (operation size not specified)

Older NASM versions report `error: operation size not specified` for an instruction like `mov [total], 5`, where neither operand says how many bytes to write. **NASM 3.01 does not.** It silently picks a size, often the wrong one:

```nasm
; sz.asm - an unsized memory operand: NASM 3.01 picks a size silently
%include "io.inc"

section .data
total:  dq 0x1111111111111111

section .text
global _start
_start:
    mov [total], 5              ; BUG: assembled as mov byte [total], 5
    print_hex qword [total]
    print_nl
    mov qword [total], 5        ; what was meant
    print_hex qword [total]
    print_nl
    sys_exit 0
```

NASM gives no error and no warning. [[Building with nkbuild|nkbuild]] catches it with its own check, `tools/nksizecheck`, before assembling:

```text
/home/you/asm/sz.asm:10: warning: memory operand has no size (mov [..]); NASM guesses one (often byte): add byte/word/dword/qword [nkbuild]
built: /home/you/asm/build/sz
```

It is a warning, so the program still builds, and runs wrongly:

```text
0x1111111111111105
0x5
```

What NASM 3.01 chose for some unsized forms (checked with `objdump`):

| Source | Assembled as |
|---|---|
| `mov [x], 5`, `inc [x]`, `dec [x]`, `neg [x]`, `not [x]`, `mul [x]`, `div [x]`, `test [x], 1` | `byte` |
| `add [x], 1`, `sub [x], 1`, `cmp [x], 0`, `or [x], 1`, `adc [x], 1`, `pop [x]` | `word` |
| `cvtsi2sd xmm0, [x]`, `fld [x]` | `dword` |
| `push [x]` | `qword` |
| `movzx eax, [x]`, `movsx rax, [x]` | error: `invalid operand sizes for instruction` |

**Fix:** whenever no register operand fixes the size, write it: `mov qword [total], 5`, `inc qword [count]`, `cmp byte [rsi], 10`, `cvtsi2sd xmm0, qword [n]`. Check suspicious code with `objdump -d -M intel build/prog`.

`nksizecheck` flags: an instruction from the integer group (`mov`, `add`, `sub`, `and`, `or`, `xor`, `cmp`, `test`, `adc`, `sbb`, `inc`, `dec`, `neg`, `not`, `mul`, `imul`, `div`, `idiv`, `pop`, `xchg`, `bt`/`bts`/`btr`/`btc`) whose first operand is unsized memory and whose second operand is missing or is not a register; every shift or rotate with unsized memory (`cl` is the count, not the size); and `cvtsi2sd`/`cvtsi2ss` with an unsized memory source. It reads the source text only, so it can miss cases hidden inside your own macros. Run it by hand with `tools/nksizecheck file.asm`.

Macro arguments are pushed, and `push [x]` is a `qword`, so `print_udec [n]` happens to work. Write `qword [n]` anyway.

### Operand size errors in macro arguments

```text
/home/you/asm/a.asm:7: error: nasmkit macro argument eax is not 64 bits: use the 64-bit register (movzx/movsx into it first if needed)
/home/you/asm/a.asm:7: error: instruction not valid with 32-bit operand size
```
```text
/home/you/asm/a.asm:7: error: nasmkit macro argument word [x] is not 64 bits: memory arguments must be qword (movzx/movsx a smaller value into a register first)
```

from `print_udec eax`, `print_udec ax`, `print_udec al`, `print_udec word [x]`, `print_udec dword [x]` or `print_udec byte [x]`. NASM sometimes adds its own error on the same line (as for `eax` above); the nasmkit message comes first.

**Cause:** macro arguments travel through 8-byte `push`/`pop` (see [[How Macro Arguments Are Passed#What you may pass]]). Anything narrower than 64 bits would push the wrong number of bytes and corrupt the stack, so every nasmkit macro checks its arguments and refuses 8/16/32-bit registers and `byte`/`word`/`dword` memory operands.

**Fix:** use the 64-bit register (`rax`), or extend first: `movzx eax, byte [n]` then pass `rax`; `movsxd rax, dword [n]`. Expressions with registers (`rbx+1`) give `error: register set not valid for operand`: compute them first with `lea rax, [rbx+1]`.

### signed dword exceeds bounds

```text
/home/you/asm/imm2.asm:5: error: nasmkit macro argument 0xffffffff does not fit in a signed 32-bit immediate: mov it into a 64-bit register first
/home/you/asm/imm2.asm:5: warning: signed dword exceeds bounds [-w+number-overflow]
```

from `print_hex 0xffffffff` or `print_udec 0x123456789`.

**Cause:** a macro argument is pushed, and `push` takes at most a **signed 32-bit** immediate (−2147483648 … 2147483647), sign-extended to 64 bits. nasmkit macros refuse numeric literals outside that range. A `%define`/`equ` constant that is too large is not caught by the check: you get only NASM's **warning**, the build succeeds, and the value is wrong (`0xffffffff` becomes `0xffffffffffffffff`, `0x123456789` becomes `0x23456789`). The Lite XL plugin does not jump to warnings; check the build log (Shift+F7).

**Fix:** load the constant into a register with `mov` (any 64-bit value), then pass the register:

```nasm
    mov rbx, 0xffffffff
    print_hex rbx
```

See [[How Macro Arguments Are Passed#The 32-bit immediate limit]].

### word, byte and other reserved words as labels

```text
/home/you/asm/word.asm:3: error: label, instruction or prefix expected at start of line, found `word'
```

from `word: dq 0`.

**Cause:** `byte`, `word`, `dword`, `qword`, `tword`, `oword`, `yword`, `zword`, register names (`rax`, `cl`...), instruction names (`loop`, `add`...) and NASM keywords (`section`, `default`, `rel`, `abs`, `strict`, `seg`, `wrt`) cannot be used as plain labels.

**Fix:** rename: `the_word`, `wordbuf`. NASM also accepts a reserved word as a label when it is prefixed with `$` (`$word: dq 0`), but renaming is clearer.

### implicit DEFAULT ABS is deprecated

```text
/home/you/asm/nr.asm:3: warning: implicit DEFAULT ABS is deprecated [-w+implicit-abs-deprecated]
```

**Cause:** a `[label]` memory operand in a file that does not include any nasmkit layer. [[syscalls.inc]] sets `default rel`; without it NASM 3 warns.

**Fix:** `%include "syscalls.inc"` (or any layer), or put `default rel` at the top of the file. See [[Sections and Data#default rel]].

---

### proc and control-flow errors

The macros in [[proc.inc]] check their structure and stop the build at the first mistake with `fatal:` (NASM's `%fatal`, so the message is never hidden behind follow-on errors). Every message, its cause and fix:

| Message | Cause | Fix |
|---|---|---|
| `fatal: condition operand [x] needs a size: write byte/word/dword/qword [...]` | memory on the left of a condition without a size | `.if qword [x] > 5` |
| `fatal: condition rax>5: put spaces around the operator (rax > 10, not rax>10)` | operator written without spaces | `.if rax > 5` |
| `fatal: a condition cannot mix && and \|\|: use nested .if or .elseif` | `&&` and `\|\|` in one condition | split into nested `.if` blocks, or `.elseif` |
| `fatal: .elseif without a matching .if` (also `.else`, `.endif`) | the block was never opened, or already closed | check the pairing; indent blocks to see it |
| `fatal: .endw without a matching .while (or an unclosed .if inside it)` | a missing `.endif` inside the loop, usually | close the inner `.if` first |
| `fatal: .until without a matching .repeat (or an unclosed .if inside it)` | same, for `.repeat` | same |
| `fatal: .break outside a .while/.repeat loop` (also `.continue`) | no loop is open | use a plain `jmp`, or put it inside the loop |
| `fatal: unclosed .if before endproc` (also `.while`, `.repeat`) | a block is still open when the proc ends | add the missing `.endif` / `.endw` / `.until` |
| `fatal: proc inside a proc: close the previous one with endproc` | a missing `endproc` before the next `proc` | add `endproc` |
| `fatal: endproc without proc`, `return outside a proc`, `local outside a proc`, `uses outside a proc` | used outside a proc | move it inside `proc` … `endproc` |
| `fatal: proc argument names must be identifiers` | e.g. `proc f, 5` | use names |
| ``symbol `..@4.next0' not defined`` (any number) | an `.if` never closed, outside a proc | add the `.endif` |
| `fatal: proc argument rax is a register name: pick another name` (also `fatal: local ecx is a register name: ...`) | an argument or local named like a register | rename it |
| `fatal: proc argument byte is an operand size word: pick another name ...` | an argument named `byte`, `word`, `dword`, `qword`, `tword`, `oword`, `yword` or `zword`: inside the proc every `byte [...]` would break | rename it (`b`, `value`) |
| `fatal: float condition: the left side must be an xmm register, not rax` | an `f` operator (`f<`, `f==` …) with an integer register or memory on the left | load the double into an `xmm` register (`movsd xmm0, [x]`) and compare that; use `<`, `u<` … for integers |

## Linker errors

### undefined reference to ... at link time

```text
/usr/bin/x86_64-linux-gnu-ld.bfd: /home/you/asm/build/nolm.o: in function `main':
/home/you/asm/nolm.asm:6:(.text+0x30): undefined reference to `cos'
collect2: error: ld returned 1 exit status
```

**Cause:** the program calls a function, but no library on the link line provides it. The line number (`nolm.asm:6`) shows the call. By case:

| Function from | Cause | Fix |
|---|---|---|
| libm (`sin`, `cos`, `sqrt`, `pow`...) | libm is not linked by default | add `; nk-libs: -lm` |
| libc (`printf`, `malloc`) in a `_start` program | linked with `ld`, no libc at all | make it a `main` program: `global main`, `cfunc main` ([[Program Entry - _start vs main]]) |
| ncurses, GTK, SDL2 | the layer was not `%include`d **in the `.asm` file itself**, so `nkbuild` did not add the libraries | `%include "ncurses.inc"` (etc.) in the `.asm` file, or add `; nk-libs: -lncursesw` |
| another C library | not known to nkbuild | `; nk-libs: -lfoo` |
| your own function | a typo, a missing `global` in another file, or it was never written | check the name; nkbuild links only one `.asm` file, so put shared code in an `.inc` file and `%include` it |

The `_start` + `printf` case looks like this (no `collect2` line, because `ld` was called directly):

```text
/usr/bin/x86_64-linux-gnu-ld.bfd: /home/you/asm/build/linkerr.o: in function `_start':
/home/you/asm/linkerr.asm:7:(.text+0x11): undefined reference to `printf'
```

See [[Building with nkbuild#Linking rules]].

### multiple definition of _start

```text
/usr/bin/x86_64-linux-gnu-ld.bfd: /home/you/asm/build/both.o: in function `_start':
/home/you/asm/both.asm:5: multiple definition of `_start'; /usr/lib/gcc/x86_64-linux-gnu/16/../../../x86_64-linux-gnu/crt1.o:(.text+0x0): first defined here
/usr/bin/x86_64-linux-gnu-ld.bfd: /usr/lib/gcc/x86_64-linux-gnu/16/../../../x86_64-linux-gnu/crt1.o: in function `_start':
(.text+0x17): undefined reference to `main'
collect2: error: ld returned 1 exit status
```

**Cause:** the program defines `_start` but includes `ncurses.inc`, `gtk.inc` or `sdl2.inc`, so `nkbuild` links with `gcc`. The C start-up code (`crt1.o`) has its own `_start`, which calls `main`.

**Fix:** rename `_start` to `main`, use `global main` and `cfunc main` ... `cret`, and read `argc`/`argv` from `edi`/`rsi`. See [[Program Entry - _start vs main]].

### cannot find entry symbol _start

```text
/usr/bin/x86_64-linux-gnu-ld.bfd: warning: cannot find entry symbol _start; defaulting to 0000000000401000
```

A **warning**: the build succeeds.

**Cause:** linked with `ld`, but there is no `global _start`. Either the line is missing or misspelt, or you wrote `cfunc main` without `global main` (so `nkbuild` did not switch to `gcc`).

The program then starts at the first byte of `.text`, which can even appear to work. A `cfunc main` started this way crashes when it returns.

**Fix:** add `global _start` (and a `_start:` label), or `global main` for a C-style program.

### relocation R_X86_64_32S ... can not be used when making a PIE object

```text
/usr/bin/x86_64-linux-gnu-ld.bfd: build/margs.o: relocation R_X86_64_32S against `.rodata' can not be used when making a PIE object; recompile with -fPIE
/usr/bin/x86_64-linux-gnu-ld.bfd: failed to set dynamic section sizes: bad value
collect2: error: ld returned 1 exit status
```

**Cause:** the object was linked with `gcc` **without `-no-pie`**, by hand or from another build system. nasmkit code uses absolute 32-bit addresses (labels as immediates in macro arguments, `[table + rbx*8]`), which a position-independent executable cannot contain. `nkbuild` always passes `-no-pie`.

**Fix:** build with `nkbuild`, or add `-no-pie` to the `gcc` command. See [[How Macro Arguments Are Passed#Labels and non-PIE linking]].

### pkg-config cannot find a package

```text
Package nosuchpkg was not found in the pkg-config search path.
Perhaps you should add the directory containing `nosuchpkg.pc'
to the PKG_CONFIG_PATH environment variable
Package 'nosuchpkg' not found
```

**Cause:** the development package for a layer is not installed. `nkbuild` runs `pkg-config --libs ncursesw`, `gtk+-3.0` or `sdl2` for programs that include those layers; the link then fails with undefined references.

**Fix:** `sudo apt install libncurses-dev libgtk-3-dev libsdl2-dev` (whichever is missing). Check with `pkg-config --modversion gtk+-3.0`. See [[Installation and Toolchain]].

---

## Crashes and wrong output

### Reading a crash report

With [[crash_report]] installed (the templates and applications do it), a crash prints:

```text

*** crash: SIGSEGV (invalid memory access) at address 0x0
  at crash.asm:9 in find_item
      9 |     mov rax, [rbx]              ; crashes when list is 0
  called from crash.asm:14 in lookup
  called from crash.asm:18 in run
  called from crash.asm:23 in _start
registers:
  rax 0000000000000000  rbx 0000000000000000  ...
```

Read it from the top:

1. **The signal** says what kind of fault:
   | Signal | Usual cause |
   |---|---|
   | `SIGSEGV ... at address 0x0` (or a small number) | a null or uninitialised pointer; a register a macro had clobbered ([[Clobbered Registers]]) |
   | `SIGSEGV` at an address just below a page boundary near `0x7ff...` | stack overflow: endless recursion (the report shows `the same call N more time(s)`) |
   | `SIGSEGV` at some other address | an index out of range, a freed or never-allocated block, a string without its NUL |
   | `SIGFPE` | `div`/`idiv` by zero, or a quotient that does not fit ([[DIV]], [[IDIV]]) |
   | `SIGILL` | an instruction this CPU does not have ([[CPU Feature Detection]]), `ud2`, or execution ran into data |
   | `SIGBUS` | a misaligned access that requires alignment, or a mapped file that shrank |
   | `SIGABRT` | the program stopped itself: a failed [[assert]], a double or invalid [[mem_free]]; the line before the report says which |
2. **`at FILE:LINE in FUNCTION`** and the source line below it: the instruction that faulted. Look at the registers it uses in the `registers:` block (here `rbx` = 0: the pointer was null).
3. **`called from`** lines: who called it, innermost first. Usually the bug is not on the crashing line but in what a caller passed (here `lookup` passed 0).

The report does not list frames of hand-written functions that do not set up `rbp` (use [[proc]] or [[cfunc]] and they appear), and in a crash inside a library routine the call site inside the innermost proc is missing (see [[crash_report#Notes]]). For more, run the program under gdb: [[Debugging with edb and gdb]].

### a block was written after mem_free

```text
nasmkit: a block was written after mem_free (use after free; run with NK_HEAP_DEBUG=1 to stop at the write): 0x7f0c5e69a010
```

**Cause:** the program wrote through a pointer to a small block it had already freed. A freed small block is filled with 0xDD and checked when it leaves the holding area; this message comes from that check, so the line in the crash report is a later [[mem_free]], not the bad write.

**Fix:** run the program again with `NK_HEAP_DEBUG=1`: the bad write then crashes at its own line. Typical causes: using an item address from [[vec_at]] after a [[vec_add]] moved the data, keeping a pointer to a value after [[map_del]], or freeing a block that something else still uses. See [[heap.inc#Debug mode: NK_HEAP_DEBUG=1]].

### Segfault at the end of _start

```text
no exit
Segmentation fault         ./build/noexit
```

**Cause:** a `_start` program that does not end with [[sys_exit]]. After the last instruction the CPU runs on into whatever follows; a `ret` from `_start` jumps to `argc` as an address.

**Fix:** end every path through `_start` with `sys_exit STATUS` (or [[fail]], [[die]]).

### Wrong values in rbx or r12–r15 after invoke returns

A loop counter or pointer the caller kept in `rbx` or `r12`–`r15` has a different value after an [[invoke]], [[ccall]] or a plain `call`: a loop ends early, a pointer goes wrong.

**Cause:** the called proc changed that register without declaring it with [[uses]] (or a hand-written function did not save it). These registers are callee-saved: the caller is entitled to find them unchanged. `invoke`/`ccall` themselves keep the stack pointer on the stack, so the stack survives; the register does not. A C library calling your proc as a callback (GTK, `qsort`) relies on the same rule and can crash in its own code.

**Fix:** list every callee-saved register the proc changes: `uses rbx, r12`. See [[uses]] for an example.

### Segfault inside a C function

Two causes produce a crash **inside** C code (gdb's backtrace shows `printf`, `gtk_...`, `SDL_...`, `qsort`... in frame 0).

**1. The stack is not 16-byte aligned at the call.** The typical picture:

```text
Program received signal SIGSEGV, Segmentation fault.
0x00007ffff7dfade7 in printf () from /usr/lib/x86_64-linux-gnu/libc.so.6
=> 0x7ffff7dfade7 <printf+39>:	movaps XMMWORD PTR [rsp+0x50],xmm0
```

A `movaps` (or another aligned SSE instruction) on an `rsp` address. It happens with a hand-written `call`. **Fix:** call C through [[ccall]] / [[ccallf]], which align the stack. See [[Stack Alignment]].

**2. A callback destroyed callee-saved registers.** C code calls your function (a `qsort` comparator, a GTK signal handler, an SDL callback) and expects `rbx`, `rbp`, `r12`–`r15` unchanged afterwards. This comparator clears them:

```nasm
; cb.asm - a qsort comparator that destroys callee-saved registers
%include "ccall.inc"
%include "io.inc"
extern qsort
section .data
nums: dq 5, 3, 9, 1, 7, 2, 8, 6, 4, 0
section .text
global main
; int cmp(const void *a, const void *b)
cmp_bad:
    mov rax, [rdi]
    sub rax, [rsi]
    xor ebx, ebx                ; BUG: rbx, rbp, r12-r15 belong to qsort
    xor ebp, ebp
    xor r12d, r12d
    xor r13d, r13d
    xor r14d, r14d
    xor r15d, r15d
    ret
cfunc main
    ccall qsort, nums, 10, 8, cmp_bad
    xor r12d, r12d
.p: print_udec qword [nums + r12*8]
    print_lit " "
    inc r12
    cmp r12, 10
    jb .p
    print_nl
    xor eax, eax
cret
```

```text
Segmentation fault         ./build/cb
```

**Fix:** write every function that C calls with [[cfunc]] ... [[cret]], which save and restore those registers. In `main` the same mistake often goes unnoticed (the C library does not use those registers after `main` returns), which makes it easy to carry into a callback.

Other causes: passing a value where C expects a pointer (`ccall puts, 5`), passing `stdscr` instead of `qword [stdscr]` to ncurses, a `double` passed with `ccall` instead of `ccallf`.

### Wrong value after a macro (rax clobbered)

```text
6 * 7 = 8
```

from

```nasm
    mov rax, 6
    imul rax, rax, 7
    print_lit "6 * 7 = "        ; a write: rax = 8 (bytes written)
    print_udec rax
```

**Cause:** every macro returns something in `rax` or uses it. **Fix:** keep values in `rbx`, `rbp`, `r12`–`r15` across macros. See [[Clobbered Registers]] and [[Your First Program#5. The mistake everyone makes once]]. nkbuild's [[nklint]] warning points at such lines: `warning: rax is read here, but `print_lit` on line 12 changed it`.

### Garbage after print_lit (rdx clobbered)

```nasm
; rdx.asm - keeps a length in rdx across print_lit (bug)
%include "io.inc"
section .rodata
name:     db "Ada"
name_len  equ $ - name
section .text
global _start
_start:
    lea rbx, [name]             ; rbx is safe across macros
    mov rdx, name_len           ; rdx is NOT: print_lit overwrites it
    print_lit "Your name, as stored on this system, is: "
    sys_write STDOUT, rbx, rdx
    print_nl
    sys_exit 0
```

```text
Your name, as stored on this system, is: AdaYour name, as stored on this system, i
```

**Cause:** [[print_lit]] is a `write(fd, buf, len)` system call, so afterwards `rdx` holds the literal's length (41), not 3. The second write printed 41 bytes starting at `name`: `Ada`, then the bytes that follow it in `.rodata`, here the literal itself. The same happens with `rsi` (it points at the literal) and with every io macro.

**Fix:** keep lengths and pointers in callee-saved registers (`r12`, `r13`...), or set `rdx` after the last macro. See [[Clobbered Registers]].

### eprint_errno prints Unknown error

```text
close(99): Unknown error
```

**Cause:** something between the failing call and [[eprint_errno]] changed `rax`, usually an `eprint_lit` that prints a prefix (it returns the number of bytes written).

**Fix:** save `rax` right after the call (`mov rbx, rax`), print the prefix, restore it (`mov rax, rbx`), then `eprint_errno`. Or use [[or_die]] / [[die]], which save it themselves. If `rax` really holds an errno outside the 62 values that `libnasmkit.a` knows, the text is also `Unknown error`; `or_die` and `die` still print the number. See [[Error Handling]].

### rsp-relative macro arguments

```text
/home/you/asm/rspbad.asm:5: error: nasmkit macro argument qword [rsp] uses rsp, which the macro's own pushes change: copy it first (mov rax, rsp / lea rax, [rsp+N]) and pass rax
```

from `print_udec qword [rsp]`, `sys_write STDOUT, rsp, 12` or any macro argument that uses `rsp`.

**Cause:** every macro pushes its arguments, moving `rsp` between them, so an `rsp`-based argument would read the wrong value. nasmkit refuses it instead of letting it run wrongly.

**Fix:** copy the value into a register first (`mov rax, [rsp]`, or `lea rax, [rsp + 8]` for an address) and pass the register, or save `rsp`-based addresses at the start of the program (`lea r13, [rsp + 8]`). See [[How Macro Arguments Are Passed#Why rsp-relative arguments break]].

### printf output out of order or missing

**Cause:** `printf` output is buffered by the C library; nasmkit's print macros write immediately. When stdout is a pipe or a file, `printf` text appears after later `print_lit` text, or at exit. [[sys_exit]], [[or_die]], [[die]] and [[fail]] end the process without flushing, so buffered `printf` text is lost.

**Fix:** `ccall fflush, 0` before switching from `printf` to print macros and before exiting with `sys_exit`; or return from `main` instead of calling `sys_exit`; or use one kind of output. See [[Program Entry - _start vs main#Mixing printf and print macros]].

### No display

```text
(gtk_hello:830030): Gtk-WARNING **: 20:17:47.271: cannot open display: 
```

```text
SDL error: No available video device
```

**Cause:** a GTK or SDL2 program started without a graphical session: over SSH without X forwarding, from a cron job, or in a terminal where `DISPLAY` / `WAYLAND_DISPLAY` are unset.

**Fix:** run it from a terminal inside your desktop session, or `ssh -X`. SDL2 programs can be tested headless with `SDL_VIDEODRIVER=dummy` (as `make test` does).

---

## Debugger and editor problems

### gdb does not know the source file

```text
No source file named first.asm.
Make breakpoint pending on future shared library load? (y or [n])
```

**Cause:** the program was built without debug info (by hand, without `-g -F dwarf`), or gdb was given a different binary from the one built from that file.

**Fix:** build with [[Building with nkbuild|nkbuild]], which always adds debug info, and start gdb on the file it printed after `built:`. In a `_start` program, also name the file in breakpoints (`break first.asm:17`, not `break 17`): see [[Debugging with edb and gdb#Always name the file in a line breakpoint]].

### edb or gdb cannot attach (ptrace)

**Symptom:** attaching to a running process fails: gdb prints `ptrace: Operation not permitted.`, and edb refuses to attach. Starting a program *under* the debugger (`edb --run`, `gdb ./prog`, F9/Shift+F9 in Lite XL) is not affected.

**Cause:** the Yama security module restricts `ptrace` to a process's own children. `cat /proc/sys/kernel/yama/ptrace_scope` shows the level: 0 = no restriction (Debian's default), 1 = children only (Ubuntu's default), 2 = root only, 3 = never.

**Fix:** start the program from the debugger instead of attaching. If you must attach, temporarily allow it with `sudo sysctl kernel.yama.ptrace_scope=0` (until reboot), or run the debugger with `sudo`.

(This setup was checked on a machine with `ptrace_scope` = 0; the messages above are gdb's standard text, not reproduced here.)

### Lite XL deprecation warnings (CommandView)

**Symptom:** Lite XL's log (command `Core: Open Log`) shows `Using CommandView:enter in a deprecated way` or `Using deprecated function CommandView:set_text`.

**Cause:** these warnings come from Lite XL 2.1's `core/commandview.lua` when a plugin uses the old prompt API (positional callbacks instead of an options table, or `set_text` before `enter`). The current `nasmkit.lua` uses the options table, so it does not trigger them. If they appear when you press Ctrl+Alt+N, Lite XL is loading an old copy of the plugin, for example a copied file in `~/.config/lite-xl/plugins/` instead of the symlink. Otherwise another plugin is the source.

**Fix:** replace the copy with the symlink (`ls -l ~/.config/lite-xl/plugins/`; see [[Installation and Toolchain#Lite XL]]) and restart Lite XL. The warnings are harmless otherwise.

### Lite XL does not jump to the error

The plugin jumps to the first `FILE:LINE: error:` (or `fatal:`) line, and to a linker error of the form `FILE:LINE:(.text+0x6): undefined reference to ...` (ld finds the line in the debug information). Warnings are marked but not jumped to (F4 visits them), and a linker error without a source line (a missing library, `cannot find -lfoo`) has nothing to jump to: see [[Lite XL Workflow#Jumping to the error]]. Press Shift+F7 for the full build log.

## See also
- [[Clobbered Registers]]
- [[How Macro Arguments Are Passed]]
- [[Stack Alignment]]
- [[Error Handling]]
- [[Building with nkbuild]]
- [[Debugging with edb and gdb]]
- [[Glossary]]
