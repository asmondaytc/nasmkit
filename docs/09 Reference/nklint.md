---
tags: [reference, tools]
aliases: [nklint: ok, NK_NO_LINT]
---
# nklint

`tools/nklint` finds the most common bug in nasmkit programs before you run them: a value kept in `rax`, `rcx`, `rdx`, `rsi`, `rdi` or `r8`–`r11` and read again after a macro, `call` or `syscall` that changed it. [[Building with nkbuild|nkbuild]] runs it on every source it assembles, so you see its warnings at every build, and in Lite XL the line gets a yellow wavy underline (F4 jumps to it).

```text
$ nkbuild trap_clobber.asm
trap_clobber.asm:13: warning: rax is read here, but `print_lit` on line 12 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
built: build/trap_clobber
```

The build still goes on: a warning is not an error. Fix the line by keeping the value in `rbx`, `rbp`, `r12`–`r15` or memory (see [[Clobbered Registers]]).

## Usage

```sh
nklint FILE.asm...          # warnings on stderr; exit status 1 if there were any
nklint --no-sizes FILE.asm  # without the size checks (struct fields and data)
nklint --stdin FILE         # the same for text on standard input, named FILE
nklint --explain MACRO      # what nklint believes MACRO changes and returns
nklint --state [--stdin] FILE LINE [REG]  # what it knows about the registers just before LINE
nklint --help               # the usage
NK_NO_LINT=1 nkbuild ...    # build without it
```

Exit status: 0 no warnings, 1 warnings (or, for `--explain`, not a nasmkit macro), 2 a usage error.

```text
$ nklint --explain read_line
read_line changes: r10, r11, r8, r9, rdi, rsi
read_line returns in: rax, rcx, rdx
```

### Unsaved text: --stdin

`nklint --stdin FILE` checks the text it reads from standard input instead of the file, and names FILE in its warnings (FILE need not exist; its folder is where nklint looks for the file's own include files). The warnings and the exit status are the same as for a file with that text. Lite XL's live lint runs it on the text of the editor while you type ([[Lite XL - Live Lint]]).

```text
$ printf '%%include "io.inc"\n_start:\n    mov rcx, 5\n    print_lit "x"\n    print_udec rcx\n' | nklint --stdin /tmp/new.asm
/tmp/new.asm:5: warning: rcx is read here, but `print_lit` on line 4 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
```

### What it knows at a line: --state

`nklint --state FILE LINE` prints, one register per line, what nklint knows about each general register just before LINE (a blank or comment line: before the next statement); with REG (any name: `ecx`, `r12d`, `xmm3`) only that one. `--stdin` reads the text from standard input and uses FILE only for where it lives (the Lite XL hover box does this for unsaved files, see [[Lite XL - Symbols and Search]]).

```text
$ nklint --state course/03-arithmetic/trap_clobber.asm 13 rax
rax: changed by `print_lit` on line 12
$ nklint --state apps/todo/src/list.asm 64
rax: the result of `invoke` on line 63
rbx: your value, set on lines 52 or 60
rcx: changed by `invoke` on line 63
...
r13: your value, set on lines 55 or 58
r14: nothing known (after the start of proc list_load, line 37)
```

- **changed by X on line N**: reading it here is what the warning is about.
- **your value, set on line N** (or "lines N or M": a different line on each path): the program set it, and nothing changed it since, on every path that leads here. **the result of X on line N**: a macro's, `call`'s or `syscall`'s result.
- **nothing known (after ...)**: at the start of a proc, after a label other code can reach, after a `call` to a routine of the file, after a macro of your own; or set on only some of the paths that lead here.
- **unreachable**: no path leads here (after `jmp`, `return`, `endproc`).

To accept one line on purpose (you know the routine keeps the register), end it with the comment `; nklint: ok`:

```nasm
    invoke pop2                         ; returns a third value in rcx
    .if rcx == 0                        ; nklint: ok (pop2's own rule)
```

## What it checks

nklint follows each procedure from top to bottom and remembers, for every register, whether a macro, call or system call destroyed its value since the program last set it. Reading such a register is reported, with the line that destroyed it.

- **Macros.** What each macro changes comes from its note in `docs/04 Macros`: the "Clobbers" line, minus the registers its "Result" section names (those hold its results, and reading them is the point). A macro without a note follows the kit's rule: it changes `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` and returns in `rax`.
- **Printing.** The printers ([[print]], [[print_lit]], [[eprint]], [[fprint]] ...) do return something in `rax` (the number of bytes written), but a program almost never wants it, while "the number I had in `rax` is gone" is the classic mistake. So when you had put a value of your own into `rax` (and did not print it), `rax` counts as changed by them; a program that reads `rax` right after a `print` without setting it before wants the count, and is left alone.
- **Calls.** `call` follows the System V rule (`rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` change; the result is in `rax`, maybe `rdx`). [[invoke]] the same. A `call` to a plain label in the same file (a hand-written routine, not a [[proc]]) may have its own rules, so after it nklint assumes nothing.
- **`syscall`** changes `rcx` and `r11`, and returns in `rax`.
- **Instructions** read and write registers as you would expect: `mov` only writes its first operand, `add` reads and writes it, `cmp` only reads, `xor ecx, ecx` only writes, `div` uses `rax` and `rdx`, `rep movsb` reads `rcx`, `rsi`, `rdi`, registers inside `[...]` are read.
- **xmm registers** count only where a macro's note says it changes them (the printers and the C-calling layers do, because C code may).

## Sizes: struct fields and data

C knows that `item->flag` is one byte and will not let you store eight bytes into it. Assembly does not: `mov [rbx + Item.flag], rax` silently overwrites the fields after `flag`. nklint closes that gap. For every memory operand whose address names a struct field (`[rbx + Item.flag]`, also with an offset, an index or a struct inside a struct: `[rbx + Out.buf + NkBuf.len]`) or a data label (`[x]` for `x: dd 0`), it compares how many bytes the instruction touches with how many the field or label has:

```text
prog.asm:12: warning: writes 8 bytes at Item.flag, which has 1: overwrites Item.pad [nklint]
prog.asm:13: warning: reads 4 of the 8 bytes of Item.total (write the size, e.g. dword [...], if that is meant) [nklint]
prog.asm:14: warning: writes 1 of the 8 bytes of Item.total (the other 7 keep their old value) [nklint]
prog.asm:15: warning: a macro argument is read as 8 bytes, but Item.flag is 1 byte: the rest is Item.pad (load it into a register first: movzx/movsx or mov with the right size) [nklint]
prog.asm:16: warning: reads 8 bytes at x, which has 4: also reads the data after x [nklint]
```

An array indexed by a register (`[counts + rcx*4]` where `counts: resd 16`) is compared with one item:

```text
prog.asm:7: warning: reads 8 bytes of counts, an array of 4-byte items: each access spans 2 items [nklint]
prog.asm:8: warning: writes 1 of the 4 bytes of each counts item (the rest keep their old value) [nklint]
```

- **What a field or label holds** comes from `struc` ... `endstruc` (`resb`, `resw`, `resd`, `resq` ...) and from data lines (`db`/`dw`/`dd`/`dq`, `resX`, `times`) in the file and every file it `%include`s, the kit's own headers too (so `NkBuf.len`, `Vec.data` ... are checked).
- **How many bytes an access touches** comes from a size word (`dword [x]`), the register on the other side (`mov eax, [x]`: 4), the instruction (`movsd`: 8, `movss`: 4, `push`/`pop`: 8), or, for an argument of a nasmkit macro, 8: macros always read their arguments as qwords.
- **Reading part of a field on purpose** (a 4-byte int kept in an 8-byte slot): write the size, `mov eax, dword [status]`, and the warning goes; the size word says you meant it.
- **Left alone:** buffers (`resb 64`, `db "text"`, a field of `resb Other_size`), vector loads of several items of an array (SIMD), `lea`, and anything whose size nklint cannot work out for certain. An address with something it cannot evaluate is skipped, never guessed.
- `nklint --no-sizes` turns these checks off; `; nklint: ok` silences one line.

Run over the whole kit, the checks found a `printf` call in the SSE note that read 4 bytes past a 4-byte variable, and four places that read the low half of an 8-byte variable on purpose (now written `dword [...]`).

## A result that is not there

A macro or call that gives a result in rax is normally taken at its word: reading rax after it is reading the result. Two cases where there is no such result are reported:

- **A proc of the program that leaves nothing in rax.** nklint first goes over every `proc` of the file and notes those that end, on every path, without putting a value in rax (a printer's byte count does not count). Reading rax after `invoke`, `call` or `ccall` of one of them reads whatever was left there:

  ```text
  ui.asm:212: warning: rax is read here, but `invoke move` (move leaves nothing in rax) on line 211 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
  ```

  A value the program computed in rax before the call is gone too. Keep it in rbx or r12-r15, or make the proc `return` it.
- **`sprint rax, ...`** with the buffer in rax: afterwards rax is the length written, not the buffer.

  ```text
  prog.asm:12: warning: rax is read here, but `sprint` (it returns the length in rax, not the buffer) on line 11 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
  ```

Code in `%macro` bodies is not taken to follow the line above it, and labels in data sections (`[section .rodata]` ... `__SECT__` inside a proc) are not code.

## Pointer types: the right struct

The size check knows how big `Item.flag` is, but not whether `rbx` really points to an `Item`. nklint also follows what registers point to, and reports a field of one struct used through a pointer to another:

```text
prog.asm:31: warning: rbx points to an Item (line 29), but File.state is a field of File [nklint]
```

It learns a register's struct from:

| Code | rbx (or rax) then points to |
|---|---|
| `mem_alloc Item_size` (also `mem_alloc_zero`, `mem_realloc`) | an `Item` (in rax) |
| `vec_init files, File_size` ... `vec_at files, rcx` / `vec_add files` | a `File` (in rax) |
| `lea rbx, [items]` where `items: resb Item_size * 10` or `istruc Item` | an `Item` |
| `mov rbx, rax`, `add rbx, Item_size`, `lea rdx, [rbx + rcx*Item_size]` | the same struct |
| `lea rdi, [rbx + Out.buf]` where `.buf: resb NkBuf_size` | an `NkBuf` (a struct inside a struct) |
| `mov rbx, [rbx + Node.next]` where the field's comment says `; Node*` | a `Node` |
| a comment `; rbx: File*` | a `File`, from that line on |
| `proc f, it ; it: Item*`, then `mov rbx, [it]` | an `Item` |

A register forgets its struct when it gets another value, when a macro or call changes it (as for the clobber check: `rbx` and `r12`-`r15` keep it), after a label reached from elsewhere, and after branches that do not agree. Nothing is ever guessed: no warning without a known struct.

## Branches and loops

- **[[.if]] / `.elseif` / `.else`:** each branch starts from the state before the `.if`; after `.endif`, a register is spoiled if it is on *any* path, so "changed in one branch, read after the `.endif`" is found.
- **[[.while]] and `.repeat` loops** are checked twice: the second time with what the end of the body left behind, so "read at the top of the loop, changed by a macro further down" is found (the loop counter in `rcx` with a `print` inside: the most common loop bug). `.break` paths join the state after the loop; after a `.break COND` or `.continue COND` the body goes on being checked (for when COND is false).
- **Labels and jumps:** a label that is only reached by jumps in the same file (`jmp`, `jcc`, `loop`) gets what those jumps bring, together with what the line above it falls through with; nklint goes over the code again until that stops changing, so loops written by hand are checked like `.while` (a value read at the top of the loop that a `print` at the bottom destroyed). A label used any other way (a `call` target, `global`, an address in data or in a macro) can be reached from elsewhere: after it nklint knows nothing and warns about nothing until registers are set again. The same after a macro of your own program (a `%macro` in your files): nklint does not know what it does.
- **Lines continued with `\`** are read as one statement.

This is why a warning almost always means a real bug: nklint stays quiet wherever it cannot be sure. It cannot see that a routine keeps more registers than its rules promise (only the library's documented exceptions, such as [[nk_utoa]] returning `rdi`, are known).

## What it found in the kit

Run over every program of the kit (apps, examples, tests, course, the examples in these notes), it found two real bugs in [[Application - snake]] (a sound effect's result stored as the last score; a step count passed in `rcx` after `arg` had changed it) and five places that read a register after a `print` changed it, or was allowed to: two course lessons (`doubles.asm`, `find.asm`), the example in [[PMAXSD]], and two tests (`fcond_test.asm`, `proc_test.asm`). Those happened to work, because `print` does not actually touch those `xmm` registers or did not change the value, but they relied on luck. All are fixed, and `make test` checks that every program in the kit stays clean.

## See also
- [[Clobbered Registers]], [[Building with nkbuild]], [[Troubleshooting#Wrong value after a macro (rax clobbered)]]
- [[nkgdb]] for finding such a bug at run time
