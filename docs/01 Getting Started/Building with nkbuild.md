---
tags: [getting-started, tools]
---
# Building with nkbuild

`tools/nkbuild` turns one `.asm` file into an executable. It reads the source to decide how to link, so there is no per-program Makefile or build script. This note covers every rule it applies, the exact commands it runs, and the top-level `Makefile`.

## Usage

```sh
nkbuild FILE.asm              # build FILE.asm -> <dir of FILE>/build/FILE
nkbuild PROJECT-DIR           # build a multi-file project -> PROJECT-DIR/build/NAME
nkbuild -f FILE.asm           # rebuild even if up to date (also --force)
nkbuild --single FILE.asm     # build FILE alone even if it is inside a project
nkbuild --static FILE.asm     # link the libraries in: runs on other machines as is
nkbuild --out-path FILE.asm   # print the output path and exit; builds nothing
```

**Project mode.** If `FILE` (or a directory above it), or the directory given, contains a file named `nkproject`, nkbuild builds that whole project instead of the single file: every source listed in `nkproject` is assembled (only those that changed) and linked into one program, `build/NAME` in the project directory. See [[Multi-file Projects]]. A directory without an `nkproject` is an error. `--single` turns project detection off.

nkbuild gives the same result **from any current directory**: it works with absolute paths, assembles each file from that file's own directory, and expands the project's source patterns relative to the project.

Options go **before** the file name. `nkbuild first.asm -f` is a usage error.

| Exit status | Meaning |
|---|---|
| 0 | built, or already up to date |
| 1 | `nasm`, `ld` or `gcc` failed (their messages are printed) |
| 2 | bad usage: unknown option, no file, the file does not exist, a directory without `nkproject`, a project whose `sources` match nothing, or `--static` for a GTK or SDL2 program |

```text
$ nkbuild --bogus x.asm
nkbuild: unknown option --bogus
$ nkbuild
usage: nkbuild [-f] [--single] [--static] [--out-path] FILE.asm|PROJECT-DIR
$ nkbuild /tmp
nkbuild: /tmp is a directory without an nkproject file
$ nkbuild nope.asm
nkbuild: no such file: nope.asm
```

The last line of a successful run is always `built: /absolute/path/to/binary`. The Lite XL plugin reads that line to know what to run (see [[Lite XL Workflow]]).

## Where the output goes

For `~/asm/prog.asm`, `nkbuild` writes three files into `~/asm/build/`:

| File | What it is |
|---|---|
| `build/prog` | the executable |
| `build/prog.o` | the object file from `nasm` |
| `build/prog.d` | the dependency list from `nasm -MD` (used for incremental builds) |

The `build/` directory is created if needed. It does not matter which directory you run `nkbuild` from: paths are resolved from the source file's location.

## What it does, step by step

1. Reads the source file and decides: `ld` or `gcc`, which `pkg-config` packages, which extra flags ([[#Linking rules]]).
2. In a source checkout, runs `make -s -C <nasmkit> lib`, so `build/libnasmkit.a` is always current (silent unless a library source changed). In an installed kit the library is used as shipped ([[#The installed kit]]).
3. Checks whether the binary is up to date ([[#Incremental builds]]). If it is, prints `nkbuild: NAME is up to date` and stops.
4. For each source to assemble: runs [[#The size check]] and [[#The register check]], then `nasm`, whose messages go through [[#Clearer messages|nkerrors]].
5. Links with `ld` or `gcc`.
6. Removes NASM's internal macro labels (`..@123.next0`) and all local labels (`scan.loop`) from the program's symbol table with `objcopy --wildcard --strip-symbol='..@*' --strip-symbol='*.*'`, so that gdb backtraces and [[crash_report]] name the function that contains the code. The debug line information is not touched; set gdb breakpoints by `file:line`.
7. Prints `built: PATH`.

Every command is printed with a leading `+ ` before it runs.

## The size check

Before assembling, nkbuild runs `tools/nksizecheck` on the source. NASM 3.01 does not report `operation size not specified`: for `mov [x], 5` it silently picks a size (here a byte). The check prints a warning for each such line:

```text
/home/you/asm/sz.asm:10: warning: memory operand has no size (mov [..]); NASM guesses one (often byte): add byte/word/dword/qword [nkbuild]
```

The build continues; fix the line by writing the size (`mov qword [x], 5`). What it looks for is listed in [[Troubleshooting#Unsized memory operands (operation size not specified)]].

## The register check

nkbuild also runs [[nklint]] on each source it assembles: it warns where a register is read after a macro, `call` or `syscall` changed it, the most common bug in nasmkit programs:

```text
trap_clobber.asm:13: warning: rax is read here, but `print_lit` on line 12 changed it (macros and calls keep only rbx, rbp, r12-r15) [nklint]
```

The build continues. `NK_NO_LINT=1 nkbuild ...` turns it off; `; nklint: ok` at the end of a line accepts that one line.

## Clearer messages

NASM's own messages go through `tools/nkerrors`, which explains the mistakes people make with the kit's macros, in the same `FILE:LINE: error:` form (so the editor still jumps to them):

```text
prog.asm:5: error: `sys_write` takes 3 arguments, not 2:  sys_write FD, BUF, COUNT  (nk doc sys_write)
prog.asm:6: error: instruction expected, found `print_udecc rax' - no instruction or nasmkit macro `print_udecc`: did you mean `print_udec` or `eprint_udec` or `print_sdec`?
prog.asm:4: error: instruction expected, found `sys_exit 0' - `sys_exit` is a nasmkit macro from syscalls.inc: is %include "syscalls.inc" missing?
```

A wrong number of macro arguments is an error (plain NASM only warns, and a macro called with no arguments silently becomes a label). See [[Troubleshooting#instruction expected]].

## The assemble command

Always the same:

```sh
nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi \
     -I <nasmkit>/include/ -I <source dir>/ -MD <dir>/build/prog.d -MT <dir>/build/prog.o -o <dir>/build/prog.o <dir>/prog.asm
```

| Flag | Why |
|---|---|
| `-f elf64` | 64-bit ELF object file, the Linux format |
| `-g -F dwarf` | DWARF debug info: gdb shows your source lines; edb shows the symbols but not the source (see [[Debug Info and .nolist Macros]]) |
| `-w+error=number-overflow` | a constant too big for its place (`BIG equ 0x100000005` passed as an argument, `mov byte [x], 300`) is an error instead of a warning: NASM would otherwise cut it down silently |
| `-w+error=pp-macro-params-multi` | a macro called with a wrong number of arguments is an error (plain NASM only warns, then reports "instruction expected" or makes a label of it) |
| `-I <nasmkit>/include/` | `%include "io.inc"` finds the nasmkit layers |
| `-I <source dir>/` | `%include "mine.inc"` finds your own include files next to the source |
| `-MD file.d -MT file.o` | write the list of files actually included, for [[#Incremental builds]] |

## Linking rules

`nkbuild` decides how to link by searching the source files for a few patterns, and, for the layers, also the list of every file each source included (from NASM's dependency file), so a layer included through your own `.inc` file counts too.

| The source contains | Linker | Libraries added |
|---|---|---|
| neither of the below (a `global _start` program) | `ld` | `libnasmkit.a` |
| `global main` (also `global foo, main`) | `gcc -no-pie` | `libnasmkit.a` + libc + C start-up code |
| `%include "ncurses.inc"` | `gcc -no-pie` | + `pkg-config --libs ncursesw` |
| `%include "gtk.inc"` | `gcc -no-pie` | + `pkg-config --libs gtk+-3.0` |
| `%include "sdl2.inc"` or `"game.inc"` | `gcc -no-pie` | + `pkg-config --libs sdl2` |
| a line `; nk-libs: FLAGS` | either | + `FLAGS`, at the end of the link line |

Details:

- The patterns are matched at the start of a line (leading spaces allowed). A `global main` inside a comment does not count; `; global main` is not matched.
- They are looked for in the sources and in the program files they `%include` (`%include "money.asm"`, two levels deep, files next to the source): a test file that includes a C-library program is linked with the C library ([[test.inc]]).
- A layer include implies `gcc` even without `global main`, because the C libraries need libc. Your program must still define `main`, not `_start` (see [[Program Entry - _start vs main]]).
- Several layer includes add up: a program with both `ncurses.inc` and `sdl2.inc` gets both sets of flags.
- `; nk-libs:` lines may appear anywhere in the file, and several are joined. Use them for anything `pkg-config` does not cover: `-lm` for the maths library, `-lpthread`, `-L/some/dir -lfoo`, or `$(pkg-config ...)`-style flags typed out by hand.
- `libnasmkit.a` is always on the link line. It is a static archive, so only the routines your program actually calls are copied in.
- `-no-pie`: nasmkit programs use absolute 32-bit addresses (labels as immediates, `[table + rbx*8]`, `push label` inside macros). A position-independent executable cannot contain those, so `gcc` is told to make an ordinary fixed-address executable. `ld` does that by default. See [[How Macro Arguments Are Passed#Labels and non-PIE linking]].

### The link commands, as printed

A `_start` program (`ld`):

```text
+ ld -o /home/you/asm/build/first /home/you/asm/build/first.o /home/you/development/nasmkit/build/libnasmkit.a
```

A `main` program with `; nk-libs: -lm`:

```text
+ gcc -no-pie -g -o /home/you/asm/build/cmain /home/you/asm/build/cmain.o /home/you/development/nasmkit/build/libnasmkit.a -lm
```

The `ncurses`, `sdl2` and `gtk` templates (`pkg-config` output on Debian):

```text
+ gcc -no-pie -g -o /home/you/asm/build/cur /home/you/asm/build/cur.o /home/you/development/nasmkit/build/libnasmkit.a -lncursesw -ltinfo
+ gcc -no-pie -g -o /home/you/asm/build/s /home/you/asm/build/s.o /home/you/development/nasmkit/build/libnasmkit.a -lSDL2
+ gcc -no-pie -g -o /home/you/asm/build/g /home/you/asm/build/g.o /home/you/development/nasmkit/build/libnasmkit.a -lgtk-3 -lgdk-3 -lpangocairo-1.0 -lcairo-gobject -lgdk_pixbuf-2.0 -latk-1.0 -lpango-1.0 -lcairo -lharfbuzz -lgio-2.0 -lgobject-2.0 -lglib-2.0 -lz
```

### Example: `nk-libs`

```nasm
; cmain.asm - a main program that calls printf and sqrt from libm
; nk-libs: -lm

%include "ccall.inc"

extern printf, sqrt

section .rodata
cstr fmt, "argc = %d, sqrt(2) = %f", 10

section .text
global main

cfunc main
    mov r12d, edi               ; argc
    ccallf sqrt, {}, {2.0}      ; xmm0 = sqrt(2.0)
    ccallf printf, {fmt, r12}, {xmm0}
    xor eax, eax                ; return 0 from main
cret
```

```text
$ nkbuild cmain.asm
+ nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I /home/you/development/nasmkit/include/ -I /home/you/asm/ -MD /home/you/asm/build/cmain.d -MT /home/you/asm/build/cmain.o -o /home/you/asm/build/cmain.o /home/you/asm/cmain.asm
+ gcc -no-pie -g -o /home/you/asm/build/cmain /home/you/asm/build/cmain.o /home/you/development/nasmkit/build/libnasmkit.a -lm
built: /home/you/asm/build/cmain
$ ./build/cmain a b
argc = 3, sqrt(2) = 1.414214
```

Leave out the `; nk-libs: -lm` line and the link fails with `undefined reference to 'sqrt'` (see [[Troubleshooting#undefined reference to ... at link time]]).

### Including a layer from your own include file

A layer can come in through your own include file, at any depth:

```nasm
; myui.inc
%include "ncurses.inc"
```
```nasm
; ui.asm
%include "myui.inc"
```

nkbuild still links the ncurses libraries: after assembling, it reads the dependency file NASM wrote for each source (`build/ui.d`, the list of every file the source included, directly or not) and adds the libraries of every layer named there. [[Application - view]] is built this way.

## Static linking: programs to give away

Which machines can run what you built:

| Program | Normal build | With `--static` |
|---|---|---|
| `_start` (no libc) | **static already**: it needs nothing but a Linux kernel (`file` says "statically linked"); about 20 KB | the same |
| `main` (libc), `ncurses.inc` | dynamic: needs the same or a newer glibc (and ncurses) on the other machine; any recent Linux distribution has them | everything linked in; runs on any x86-64 Linux; about 1 MB (ncurses still reads the terminal description from `/usr/share/terminfo` at run time, as every terminal program does) |
| `gtk.inc`, `sdl2.inc`, `game.inc` | dynamic: the other machine needs the library installed (Debian: `apt install libgtk-3-0` / `libsdl2-2.0-0`) | refused (exit 2): these libraries load drivers, themes and fonts at run time, so they cannot be linked in |

```text
$ nkbuild --static cprog.asm
+ nasm ...
+ gcc -no-pie -static -g -o /home/you/asm/build/cprog /home/you/asm/build/cprog.o /home/you/development/nasmkit/build/libnasmkit.a
built: /home/you/asm/build/cprog
$ file build/cprog
build/cprog: ELF 64-bit LSB executable, x86-64, ..., statically linked, ...
$ nkbuild --static sdl_demo.asm
nkbuild: --static: sdl2 programs cannot be linked statically: the library loads
  its video/audio drivers and themes at run time. Give people the normal build;
  they need the library installed (Debian: apt install libsdl2-2.0-0 / libgtk-3-0).
```

In a project write `static = yes` in `nkproject` instead of passing the flag. Building again without `--static` relinks the program dynamically (nkbuild remembers how each program was linked, in `build/.NAME.link`). Debug information stays in either case; `strip build/prog` makes the file smaller for giving away (but crash reports then show addresses instead of source lines).

## Incremental builds

`nkbuild` skips the build when the binary is newer than **all** of these:

- the source file;
- every file the source actually included, directly or indirectly, as recorded by `nasm -MD` in `build/prog.d` on the previous build;
- `build/libnasmkit.a`;
- `nkbuild` itself.

So editing `io.inc`, your own `mine.inc`, or a routine in `lib/` causes a rebuild; editing an unrelated `.inc` does not. The dependency file for `first.asm` looks like this:

```make
/home/you/asm/build/first.o : \
  /home/you/asm/first.asm \
  /home/you/development/nasmkit/include/io.inc \
  /home/you/development/nasmkit/include/syscalls.inc \
  /home/you/development/nasmkit/include/proc.inc \
  /home/you/development/nasmkit/include/ccall.inc
```

Files pulled in with `incbin` are listed by `nasm -MD` too, so they count as well. A space in a path is written `\ ` in this file; `nkbuild` reads it back correctly, so directories with spaces in their names work.

The check uses file modification times. It does not see a change to an installed C library (`libgtk-3`, ...) or to the system's `nasm`/`ld`: rebuild with `-f` after a system upgrade if a program misbehaves. `nkbuild -f` always rebuilds.


In a project the same check is made **per source file** (each object against its own dependency file): only the sources that changed, or include a changed file, are reassembled; the program is relinked if any object, `libnasmkit.a`, `nkproject` or `nkbuild` is newer than it. See [[Multi-file Projects#Incremental builds]].

nkbuild always assembles from the source file's own directory, so relative `%include` and `incbin` paths are relative to the `.asm` file, wherever you start nkbuild from (editor, another terminal directory, `make`). Files pulled in with `incbin` are tracked as dependencies too: change `data.bin` and the program is rebuilt.

## The Makefile

The top-level `Makefile` builds the library and the examples, runs the tests and installs the kit. Run it from the nasmkit directory.

| Target | What it does |
|---|---|
| `make` / `make all` | `lib` + `examples` |
| `make lib` | assembles `lib/*.asm` into `build/lib/*.o` and archives them into `build/libnasmkit.a` |
| `make examples` | builds every `examples/*.asm` into `examples/build/` (with `nkbuild --force`) |
| `make run-NAME` | builds `examples/NAME.asm` if needed, then runs it: `make run-hello` |
| `make apps` | builds the programs of `apps/` that are installed as commands (seek, ff, dupes, view, nkdu), each with `nkbuild` |
| `make test` | runs `tests/run.sh` (see [[Running the Tests]]) |
| `make audit` | only the random-input checks and the documentation programs (`tests/audit/run.sh`; also part of `make test`) |
| `make bench` | assembly against C++ and Python ([[Benchmark - Assembly, C++ and Python]]); about 2 minutes |
| `make bench-seek` | [[Application - seek]] against GNU grep and ripgrep: `bench/results/SEEK.md` |
| `make install`, `make uninstall`, `make install-editor`, `make dist`, `make deb` | install the kit, the editor plugin, or make a tarball or a Debian package: see [[Installation and Toolchain#Installing the kit]] |
| `make clean` | deletes `build/`, `examples/build/` and `tests/build/` |

Make decides whether an example needs rebuilding from the example source, every `include/*.inc` and the library. When it does, it calls `nkbuild --force`.

```text
$ make run-hello
./examples/build/hello
Hello from NASM on Linux x86-64!
My PID is 825752
I was given 0 argument(s).
```

The library objects use the same `nasm -MD` dependency tracking as `nkbuild`. The library flags are `-f elf64 -g -F dwarf -w+error=number-overflow -I include/ -I lib/`; override the assembler with `make NASM=/path/to/nasm`.

## Building by hand

What `nkbuild` does, written out, in case you need to build elsewhere:

```sh
NK=~/development/nasmkit
make -C $NK lib
nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I $NK/include/ -o prog.o prog.asm
ld -o prog prog.o $NK/build/libnasmkit.a                          # _start program
gcc -no-pie -g -o prog prog.o $NK/build/libnasmkit.a $(pkg-config --libs gtk+-3.0)   # main program
```

Without `-no-pie`, `gcc` refuses: see [[Troubleshooting#relocation R_X86_64_32S ... can not be used when making a PIE object]].

## The installed kit

After `make install` ([[Installation and Toolchain#Installing the kit]]), `PREFIX/bin/nkbuild` is a symlink to `PREFIX/share/nasmkit/tools/nkbuild`. nkbuild follows the symlink to find the kit, so it uses `PREFIX/share/nasmkit/include/` and `PREFIX/share/nasmkit/build/libnasmkit.a`:

```text
+ nasm -f elf64 -g -F dwarf -w+error=number-overflow -w+error=pp-macro-params-multi -I /home/you/.local/share/nasmkit/include/ -I /home/you/asm/ ...
```

An installed kit has no library sources and no `Makefile`, so step 2 is skipped: the library is used as it was built when you ran `make install`. If it is missing, nkbuild stops with `nkbuild: .../build/libnasmkit.a is missing (run make in ...)`. To get a newer library into the install, update the checkout and run `make install` again.

## See also
- [[Multi-file Projects]]
- [[Your First Program]]
- [[Starting a Program with nknew]]
- [[Program Entry - _start vs main]]
- [[Lite XL Workflow]]
- [[Troubleshooting]]
