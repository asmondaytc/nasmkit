---
tags: [reference, meta]
---
# Writing the Docs

How this vault is organised, and the rules every note follows. Read this before adding or changing notes.

`tools/doccheck` (run by `make test`) enforces four of these rules: every public macro in `include/*.inc` has a note; every `[[wikilink]]` (also `[[note#heading]]`) resolves to a note, an alias or a heading; every macro note has the sections Syntax, Example and See also; and the [[Macro Index]] is what `tools/docindex` generates (`tools/docindex --check`). It prints the problems and exits 1 when there are any (`-v` also prints the summary when there are). After adding or changing a macro note, run `tools/docindex` to regenerate the index.

`make test` also builds every complete program in the notes (`tests/audit/doc_programs.py`, see [[#Code in notes]]).

## Layout

| Folder | Holds | Note names |
|---|---|---|
| `01 Getting Started` | install, first program, build, editor, debugging, tests | Title Case sentences |
| `02 Concepts` | the ideas you need to use the macros well | Title Case |
| `03 Layers` | one note per include file: overview + table of its macros | the file name: `io.inc` |
| `04 Macros/<layer>` | **one note per macro** | the macro name exactly: `print_udec` |
| `05 Constants` | tables of every `%define` constant, grouped | Title Case |
| `06 Library` | the `nk_*` runtime routines in `libnasmkit.a` | `libnasmkit Routines` (each `nk_*` name is an alias) |
| `07 Examples` | a walkthrough of each program in `examples/` and `apps/` | `Example - <name>`, `Application - <name>` |
| `08 Recipes` | task-oriented how-tos | `Recipe - <task>` |
| `09 Reference` | indexes, troubleshooting, this note | Title Case |
| `10 NASM` | the NASM language: syntax, directives, preprocessor, command line | Title Case |
| `11 Instructions` | x86-64 instruction reference: overviews at the top, `General Purpose/` and `SIMD and Floating Point/` subfolders | instruction notes: the mnemonic in UPPER CASE (`SHL`); related mnemonics are `aliases:` (`SAL`); family notes in Title Case |
| `12 Course` | the lessons of the course (their programs are in `course/`) | `Lesson NN - Title` |

Note names are unique across the vault, so a plain `[[name]]` always works.

**Macros whose names start with a dot** (`.if`, `.while`, …) are documented in a note named **without** the dot (`if.md`): file names starting with a dot are hidden on Linux and by Obsidian. The note lists the real name in its frontmatter, `aliases: [".if"]` and `macro: ".if"` (which `tools/docindex` shows in the Macro Index), uses `# .if` as its title, and is linked as `[[if|.if]]` (in a table: `[[if\|.if]]`). `tools/doccheck` enforces this.

## Linking

- Link the **first** mention of any macro, concept, constant group or layer in a note: `[[sys_write]]`, `[[Error Handling]]`, `[[io.inc]]`.
- Link to a section with `[[Building with nkbuild#Linking rules]]`.
- Every macro note ends with a **See also** list of closely related macros and notes.

## Macro note template

Every macro note uses these sections, in this order. Leave a section out only if it truly does not apply. Under the hood is optional for simple macros.

````markdown
---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# print_udec

One or two sentences: what it does, in plain words.

## Syntax
```nasm
print_udec VALUE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `VALUE` | number to print | register, immediate, label, `qword [mem]` |

## Result
What changes: return registers, output written, files created, flags.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
    sys_getpid
    print_udec rax
    print_nl
```

## Notes
Pitfalls, edge cases, limits, error values.

## Under the hood
What it expands to or which `nk_*` routine it calls.

## See also
- [[eprint_udec]]: same, to stderr
- [[Clobbered Registers]]
````

Syscall macro notes add a **Syscall** line under the title: number, the man page (`man 2 write`), and the C prototype.

## Instruction note template

Instruction notes have these sections: a summary, then **Forms** and **Extension** lines, **Operation** (pseudo-code), **Flags** (a table, or "Not affected."), **Examples**, **Notes**, **See also**. Every stated result and flag effect was checked by running it on the CPU.

## Code in notes

- Every code block is `nasm` (or `sh`, `lua`, `make`).
- Every code block that shows a **complete program** has been built with `tools/nkbuild` and run. `make test` builds them all again (`tests/audit/doc_programs.py`: a `nasm` block that defines `_start:`, `main:`, `proc main` or `cfunc main`); a block followed by a `text` block showing `error:` must fail to build. A program that cannot be built on its own (it needs a data file) has the comment `<!-- doccheck: skip REASON -->` on the line before its block; one that shows an assembly error, `<!-- doccheck: fails -->`. Fragments use only real macro names and correct argument orders.
- Show the expected output after a program, in a `text` block.

## Style

- Explain for a capable programmer who is new to x86-64 Linux assembly, or rusty.
- Short sentences. Say what something does before how it works.
- No marketing words. No "simply", no "just".
- Registers in lower case: `rax`. Macros and files in code spans: `sys_write`, `io.inc`.
