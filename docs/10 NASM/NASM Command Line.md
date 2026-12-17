---
tags: [nasm, reference, tools]
---
# NASM Command Line

Every option of `nasm` 3.01 that matters on Linux, with what nkbuild uses and why. `nasm -h` lists the options; `nasm -h all` lists everything including warning names and limits; `nasm -h -w`, `-h -L`, `-h -f`, `-h -M` show one topic.

```text
Usage: nasm [-@ response_file] [options...] [--] filename
```

## The command nkbuild runs

```sh
nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I "$ROOT/include/" -I "$srcdir/" -MD "$dep" -MT "$obj" -o "$obj" "$src"
```

| Part | Meaning |
|---|---|
| `-f elf64` | 64-bit ELF object file for Linux |
| `-g -F dwarf` | DWARF debug info, so gdb shows source lines (edb shows the symbols, not the source) ([[Debugging with edb and gdb]]) |
| `-w+error=number-overflow` | a constant too big for its field is an error, not a warning |
| `-w+error=pp-macro-params-multi` | calling a kit macro with the wrong number of arguments is an error ([[Multi-line Macros]]) |
| `-I "$ROOT/include/"` | find `io.inc` and the other layers (a project's `include =` directories are added after it) |
| `-I "$srcdir/"` | find files next to the source, whatever the current directory ([[Include Files and Search Paths#Where NASM looks]]) |
| `-MD "$dep" -MT "$obj"` | assemble **and** write a make-style dependency file naming `$obj` as the target |
| `-o "$obj"` | output file |

Then nkbuild links with `ld` or `gcc -no-pie` ([[Building with nkbuild#Linking rules]]). By hand:

```sh
nasm -f elf64 -g -F dwarf -o h.o h.asm
ld -o h h.o            # programs with _start and no libc
./h; echo "exit=$?"
```
```text
exit=7
```

(for a program that does `mov edi, 7` / `mov eax, 60` / `syscall`).

## Output

| Option | Effect |
|---|---|
| `-f FORMAT` | output format. `elf64` for Linux x86-64; also `elf32`, `elfx32`, `bin`, `win64`, `macho64`, … (`nasm -h -f`). The default is `bin` (flat binary) |
| `-o FILE` | output file. Default: the source name with `.o` for ELF (`b.asm` → `b.o`) |
| `--keep-all` | keep the output files even when there are errors (normally they are deleted) |
| `-g` | generate debug info in the default format for the output format (DWARF for `elf64`) |
| `-F FORMAT` | debug format: `dwarf` (default for ELF) or `stabs` |
| `-gdwarf` | same as `-g -F dwarf` |
| `--reproducible` | avoid run-to-run differences in the output |
| `--gprefix S`, `--gpostfix S` | add S before/after every global, extern and common symbol name |
| `--lprefix S`, `--lpostfix S` | same for local symbols |

Forgetting `-f elf64` assembles a flat 16-bit binary and fails on 64-bit code: `error: instruction not supported in 16-bit mode`.

## Listing and preprocessing

| Option | Effect |
|---|---|
| `-l FILE` | write a listing: addresses, bytes and source side by side |
| `-Lflags` | add to the listing: `b` built-in macros, `d` decimal counts, `e` preprocessed lines, `f` ignore `.nolist`, `F` ignore `[list -]`, `m` macro calls with arguments, `p` a listing every pass, `s` all single-line macro definitions, `w` flush after every line, `+` all except `w` |
| `-E` (or `-e`) | preprocess only; write the result to stdout (or `-o FILE`) |
| `-a` | assemble without preprocessing (no `%` directives, no macros) |

Examples and real output: [[Listing Files and Preprocessor Output]].

## Preprocessor

| Option | Same as |
|---|---|
| `-DNAME` | `%define NAME` (empty) |
| `-DNAME=VALUE` | `%define NAME VALUE` |
| `-UNAME` | `%undef NAME` |
| `-IDIR` | add DIR to the include path (trailing `/` optional in 3.01) |
| `-PFILE`, `--include FILE` | `%include "FILE"` before the source |
| `--before 'LINE'` | insert LINE before the source: `--before 'default rel'` |
| `--pragma 'STR'` | run `%pragma STR` first |
| `--bits N` | `--before 'bits N'` |
| `--no-line` | ignore `%line` directives in the input |

```sh
nasm -f elf64 -DDEBUG -DLEVEL=2 -o prog.o prog.asm
```

`-D` values are single-line macros, visible to `%ifdef` and `%if`. See [[Conditional Assembly]].

## Dependencies: -M family

| Option | Effect |
|---|---|
| `-M` | print make dependencies to stdout and do **not** assemble |
| `-MD FILE` | assemble **and** write dependencies to FILE |
| `-MF FILE` | write the `-M` output to FILE |
| `-MT TARGET` | target name in the rule (default: the output file name) |
| `-MQ TARGET` | same, quoting characters special to make (`a$b.o` → `a$$b.o`) |
| `-MP` | add an empty rule for each dependency, so make does not fail when a header is deleted |
| `-MG` | treat missing include files as generated: list them instead of failing |
| `-MW` | Watcom wmake syntax |

```sh
$ nasm -f elf64 -M -MP d.asm
d.o : d.asm inc.inc

d.asm :

inc.inc :
```

Files used by `incbin` and `%depend` are listed too. This is how nkbuild knows when to rebuild ([[Building with nkbuild#Incremental builds]]).

## Optimisation: -O

| Option | Effect |
|---|---|
| `-O0` | no optimisation: jumps and immediates get their long forms |
| `-O1` | minimal: signed-byte immediates are shortened (`add rax, 1` → `48 83 C0 01`), but forward jumps stay near and `mov rax, 1` keeps its 10-byte form |
| `-Ox` | multipass (the default): smallest encodings, as many passes as needed |
| `-Ov` | print the number of passes at the end |

The same source with `-O0` and with the default:

```text
-O0:   E901000000   jmp .x         -Ox:  EB01         jmp .x
       48B801000000000000-             B801000000   .x: mov rax, 1
       00           .x: mov rax, 1
       480501000000 add rax, 1         4883C001     add rax, 1
```

`-Ov` reports: `info: assembly required 1+1+2 passes`. Use `strict` to pin one operand's size instead of turning optimisation off ([[Effective Addresses#Size and strict]]).

## Warnings and errors

| Option | Effect |
|---|---|
| `-w+NAME`, `-WNAME` | enable a warning |
| `-w-NAME`, `-Wno-NAME` | disable a warning |
| `-w+all`, `-Wall` | enable every warning |
| `-w+error`, `-Werror` | make every warning an error |
| `-w+error=NAME`, `-Werror=NAME` | make one warning an error |
| `-Xgnu` (default), `-Xvc` | message format: `a.asm:6: error: …` or `a.asm(6) : error: …` |
| `-s` | messages to stdout instead of stderr |
| `-ZFILE` | messages to FILE |
| `--info[=N]` | show informational messages |

An unknown warning name is accepted silently unless `-w+unknown-warning` is on: `nasm: warning: unknown warning name: nosuch [-w+unknown-warning]`. The full catalogue: [[NASM Warnings]].

## Limits

`--limit-X N` raises or lowers an internal limit (`nasm -h --limit`):

| Limit | Default |
|---|---|
| `passes` | unlimited |
| `stalled-passes` | 1000 |
| `macro-levels` | 10000 |
| `macro-tokens` | 10000000 |
| `mmacros` | 100000 |
| `rep` | 1000000 |
| `eval` | 8192 |
| `lines` | 2000000000 |

`%pragma limit NAME N` does the same from the source.

## Other options

| Option | Effect |
|---|---|
| `-v`, `--v` | print the version (`NASM version 3.01`) |
| `-h`, `--help`, `-h all`, `-h topics` | help |
| `-@ FILE` | read options from FILE, one per line |
| `-t` | limited SciTech TASM compatibility |
| `--debug[=N]` | NASM's internal debugging output |
| `--` | end of options (for a file name starting with `-`) |

Environment: `NASMENV` holds default options, read before the command line (`NASMENV="-Iinc/"`).

A response file:

```sh
$ printf -- '-f elf64\n-o resp.o\n' > opts.rsp
$ nasm -@ opts.rsp b.asm          # creates resp.o
```

## See also
- [[Building with nkbuild]]
- [[Listing Files and Preprocessor Output]]
- [[NASM Warnings]]
- [[Output Format ELF64]]
- [[Include Files and Search Paths]]
- [[Installation and Toolchain]]
