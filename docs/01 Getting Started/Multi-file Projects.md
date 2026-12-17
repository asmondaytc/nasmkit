---
tags: [guide]
aliases: [nkproject, Projects]
---
# Multi-file Projects

A program that grows past a few hundred lines is easier to work on when it is split into files: one for the main flow, others for groups of functions, and **header files** (`.inc`) that tell each file what the others provide. nasmkit builds such a program as a **project**: a directory with a small `nkproject` file.

## Start one

```text
$ nknew project myapp
created: /home/you/asm/myapp
$ cd myapp && find . -type f | sort
./.gitignore
./include/greet.inc
./Makefile
./nkproject
./src/greet.asm
./src/main.asm
```

In Lite XL, **Ctrl+Alt+N**, choose `project`, and give the directory: it is created and `src/main.asm` opens. (`nknew` and `nkbuild` are in `tools/`; put them on your `PATH`, for example with symlinks in `~/bin`.)

| File | Purpose |
|---|---|
| `nkproject` | marks the directory as a project; settings below |
| `src/main.asm` | `_start` and the main flow |
| `src/greet.asm` | two helper functions (`greet`, `count_chars`) |
| `include/greet.inc` | their declarations, included by both `.asm` files |
| `tests/greet_test.asm` | tests of `count_chars` ([[test.inc]]); `nk test` (or `make test`) builds each `tests/*_test.asm` with the project's sources except the one with the entry point, and runs it ([[nk#nk test]]) |
| `Makefile` | `make`, `make run`, `make test`, `make clean` (calls `nkbuild` and `nktest`) |
| `.gitignore` | ignores `build/` |

## Build and run

```text
$ nkbuild .
+ nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I ~/nasmkit/include/ -I /home/you/asm/myapp/include/ -I /home/you/asm/myapp/src/ -MD /home/you/asm/myapp/build/obj/src/greet.d -MT /home/you/asm/myapp/build/obj/src/greet.o -o /home/you/asm/myapp/build/obj/src/greet.o /home/you/asm/myapp/src/greet.asm
+ nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I ~/nasmkit/include/ -I /home/you/asm/myapp/include/ -I /home/you/asm/myapp/src/ -MD /home/you/asm/myapp/build/obj/src/main.d -MT /home/you/asm/myapp/build/obj/src/main.o -o /home/you/asm/myapp/build/obj/src/main.o /home/you/asm/myapp/src/main.asm
+ ld -o /home/you/asm/myapp/build/myapp /home/you/asm/myapp/build/obj/src/greet.o /home/you/asm/myapp/build/obj/src/main.o ~/nasmkit/build/libnasmkit.a
built: /home/you/asm/myapp/build/myapp
$ ./build/myapp
Hello, world!
argv[0] has 2 slashes
```

- `nkbuild` accepts the project directory **or any file inside it**: `nkbuild src/main.asm` builds the whole project. It walks up from the file until it finds an `nkproject`. This is why **F7 in Lite XL** on any project file builds the project, and **F5** runs `build/myapp`.
- It works from any current directory: `nkbuild ~/asm/myapp` from elsewhere does the same.
- Objects go to `build/obj/…` (mirroring the source paths), the program to `build/NAME`.

## Incremental builds

Each source is reassembled only when it, or a file it includes, changed (NASM records the includes with `-MD`); the program is relinked when any object, `libnasmkit.a`, `nkproject` or `nkbuild` changed.

```text
$ nkbuild src/main.asm
nkbuild: myapp is up to date
built: /home/you/asm/myapp/build/myapp
$ touch src/greet.asm && nkbuild .
+ nasm ... /home/you/asm/myapp/src/greet.asm
+ ld -o /home/you/asm/myapp/build/myapp ...
built: /home/you/asm/myapp/build/myapp
$ touch include/greet.inc && nkbuild . | grep -c "^+ nasm"
2
```

Changing one source reassembles that one file; changing a header reassembles every file that includes it. `nkbuild -f` rebuilds everything.

## The nkproject file

`key = value` lines; `#` starts a comment; every key is optional.

| Key | Meaning | Default |
|---|---|---|
| `name` | program name: `build/NAME` | the directory's name |
| `sources` | source files, as shell patterns relative to the project, separated by spaces; `**` matches subdirectories | `src/**/*.asm`, or `*.asm` when there is no `src/` |
| `include` | extra `%include` directories, space-separated | `include`, if it exists |
| `libs` | extra linker flags (`-lm`) | none |
| `pkgs` | extra `pkg-config` packages | none |
| `static` | `yes`: link the libraries into the program, as `nkbuild --static` ([[Building with nkbuild#Static linking: programs to give away]]) | no |

The template's file:

```text
# myapp - nasmkit project. Build with:  nkbuild .   (or make, or F7 in Lite XL)
name    = myapp
sources = src/*.asm
include = include
# libs  = -lm          extra linker flags
# pkgs  = gtk+-3.0     extra pkg-config packages (usually detected by itself)
```

Linking follows the usual [[Building with nkbuild#Linking rules|rules]], decided over **all** the sources: if any file has `global main` or includes [[ncurses.inc]], [[gtk.inc]] or [[sdl2.inc]], the project is linked with `gcc`; `; nk-libs:` lines in any file are collected.

## Sharing functions between files: the header convention

A function defined in one file and called from another must be **global** in the first and **extern** in the second. nasmkit projects use one rule for this:

> **A header declares each shared name with `extern`. Every file that uses the names includes the header, and so does the file that defines them. Do not write `global` for those names.**

```nasm
; include/greet.inc - interface of src/greet.asm (comments shortened)
%ifndef GREET_INC
%define GREET_INC

extern greet                    ; greet(name) - print a greeting
extern count_chars              ; count_chars(str, char) -> rax = occurrences

%endif
```

When NASM sees `extern greet` and then a definition of `greet` in the same file, it makes `greet` global on its own. So `greet.asm` includes `greet.inc` and simply defines the [[proc]]; `main.asm` includes it and calls `invoke greet, world`. The header is the single place that lists the interface, and the defining file cannot drift away from it.

Adding `global greet` as well is an error in NASM 3.01:

```text
/home/you/asm/myapp/src/greet.asm:10: error: label `greet' inconsistently redefined
/home/you/asm/myapp/include/greet.inc:10: info: label `greet' originally defined here
```

Data shared between files works the same way (`extern table` in the header, `table: dq …` in one file). Names that stay inside one file need nothing; prefer local labels (`.loop`) inside procedures.

The include guard (`%ifndef GREET_INC`) makes including the header twice harmless.

## make and the Makefile

```make
# myapp: make builds with nkbuild (which tracks every dependency itself)
NKBUILD ?= nkbuild

.PHONY: all run clean
all:
	@$(NKBUILD) .
run: all
	./build/myapp
clean:
	rm -rf build
```

`make run` builds (if needed) and runs. `NKBUILD` can point to `nkbuild` when it is not on the `PATH`: `make NKBUILD=~/nasmkit/tools/nkbuild`.

## Building one file on its own: --single

`nkbuild --single FILE` builds `FILE` as a stand-alone program instead of building the whole project, but still with the project's `include =` directories on the include path, so the file can use the project's headers. That suits a test program kept inside the project, or a quick check that one source assembles:

```text
$ nkbuild --single src/greet.asm
+ nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I /home/you/nasmkit/include/ -I /home/you/asm/myapp/include/ -I /home/you/asm/myapp/src/ -MD /home/you/asm/myapp/src/build/greet.d -MT /home/you/asm/myapp/src/build/greet.o -o /home/you/asm/myapp/src/build/greet.o /home/you/asm/myapp/src/greet.asm
+ ld -o /home/you/asm/myapp/src/build/greet /home/you/asm/myapp/src/build/greet.o /home/you/nasmkit/build/libnasmkit.a
/usr/bin/x86_64-linux-gnu-ld.bfd: warning: cannot find entry symbol _start; defaulting to 0000000000401000
built: /home/you/asm/myapp/src/build/greet
```

The output goes to `build/` next to the file, as for any single file. `greet.asm` has no `_start`, so `ld` warns and the result is not a usable program: it shows that the file assembles on its own.

## Complete applications

Four full programs in the nasmkit repository are built exactly this way and are worth reading as models:
- [[Application - todo]]: a full-screen terminal program in three files (`apps/todo`)
- [[Application - notes]]: a GTK editor in two files (`apps/notes`)
- [[Application - snake]]: an SDL2 game in three files (`apps/snake`), its rules in a file with no SDL so they can be tested alone
- [[Application - breakout]]: the same structure (`apps/breakout`), with physics in doubles

## See also
- [[Building with nkbuild]], [[Starting a Program with nknew]], [[Lite XL Workflow]]
- [[proc]], [[invoke]]: functions with the C calling convention, callable across files
- [[Sections and Directives]] (`global`, `extern`), [[Include Files and Search Paths]]
