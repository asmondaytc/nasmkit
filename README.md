# nasmkit

x86-64 Linux assembly with NASM, without the busywork: macro libraries for
system calls, ANSI terminal control, ncurses, GTK 3 and SDL2, a one-command
build that picks the right linker and libraries, and a Lite XL plugin that
builds, runs and opens programs in edb or gdb, marks errors and warnings in
the code (F4 to visit them) and can build on every save.

## Installing

From a checkout (needs NASM, binutils, gcc, make, python3, pkg-config;
`tools/nkcheck` lists what is missing and the Debian package for it):

```sh
make install                 # kit -> ~/.local/share/nasmkit, the tools (nk, nkbuild ...) and seek/ff/dupes/nkdu/nkview -> ~/.local/bin
make install PREFIX=/opt/nk  # elsewhere
make deb                     # a Debian package (sudo apt install ./nasmkit_*.deb)
make install-editor          # link the Lite XL plugin into ~/.config/lite-xl/plugins
make uninstall               # remove it again
make dist                    # nasmkit-VERSION.tar.gz to copy to another machine
```

The tools find the kit relative to their own location; the Lite XL plugin
looks in `$NASMKIT_HOME`, `~/.local/share/nasmkit`, `/usr/local/share/nasmkit`,
`/usr/share/nasmkit` (the Debian package) and `~/development/nasmkit`.

## Documentation

The full manual is an Obsidian vault in [`docs/`](docs/Home.md): open the
`docs` folder as a vault in Obsidian (or read the Markdown anywhere). It has a
note for every macro, the concepts behind them, constant tables, example
walkthroughs, how-to recipes and troubleshooting. Start at `docs/Home.md`.
New to x86-64 assembly? The course (`docs/12 Course/Course Overview.md`)
goes from the first system call to games, ncurses and SIMD in fifteen
lessons, with exercises whose solutions are tested programs in `course/`.
`nk doc NAME` shows any note in the terminal.

`make test` runs `tools/doccheck`: it fails if a macro has no note, a link
is broken or the Macro Index is out of date; it also builds every complete
program shown in the notes. After editing macro notes, run `tools/docindex`
to refresh the Macro Index.

## Toolchain

| Piece | Used for |
|-------|----------|
| NASM 3.x | assembler (Intel syntax, DWARF debug info) |
| ld / gcc | `ld` for pure-syscall programs, `gcc -no-pie` when libc or a C library is used |
| edb | GUI debugger (F9 in Lite XL) |
| gdb | terminal debugger (Shift+F9) |
| Lite XL 2.1 | editor; plugin in `editor/lite-xl/nasmkit.lua` |
| libncursesw, libgtk-3, libsdl2 | optional layers |

## Layout

```
include/            %include these from your programs
  syscalls.inc      Linux syscall numbers, constants, errno, sys_* macros, print_lit, cstr
  io.inc            print numbers (dec/hex) and strings, parse_udec, or_die/die/fail
  file.inc          read_file/write_file, next_line, buffered read_line reader
  term_ansi.inc     ANSI colors/cursor/raw-mode macros (no libraries; includes io.inc)
  ccall.inc         ccall / ccallf: C ABI calls (ints + doubles), stack alignment; cfunc/cret
  proc.inc          proc/endproc with named args and locals, invoke; .if/.while/.repeat
  fmt.inc           print/eprint/fprint/sprint: C-style formatting (%d %x %s %f ...)
  str.inc           compare, copy, search, split, trim strings; parse numbers; mem_*
  heap.inc          mem_alloc/mem_free/mem_realloc without libc (catches double free)
  vec.inc           growable arrays of any element size, vec_sort (stable)
  map.inc           hash maps: string keys -> 64-bit values
  buf.inc           growable byte buffer / string builder: buf_str, buf_print, buf_write
  ini.inc           INI config files: ini_load, ini_get, ini_get_num, ini_get_bool
  args.inc          argv and environment: args_init, arg I, env_get NAME
  opts.inc          command-line options from a table: opt_flag/number/size/string/list/choice,
                    opts_parse (-il, -j4, --jobs=4, --), automatic -h/--help, GNU-style messages,
                    optional values (opt_optional), negative numbers, subcommands (opts_command)
  dir.inc           directories and paths: dir_open/dir_next, dir_walk (whole trees),
                    path_join/base/dir/ext, file_type/file_size/is_dir, glob_match, remove_tree (rm -r);
                    walks with per-directory data and after calls (WALK_POST)
  net.inc           TCP without libc: resolve (hosts + DNS), tcp_connect/listen/accept, timeouts
  hash.inc          xxh64 (fast, ~16 GB/s) and sha256 (SHA-NI or plain): memory, streams, files
  thread.inc        threads, futex mutex, atomics, parallel_for, work queues (no libc)
  regex.inc         regular expressions (grep -E / Python re syntax, groups), linear time; regex_find_line for grep
  spawn.inc         run other programs: run, run_cmd, run_capture, pipe_run, spawn/wait_pid, timeouts
  time.inc          clocks, sleep_ms, dates (time_format, time_split)
  random.inc        seeded or OS-seeded random numbers, unbiased ranges
  debug.inc         dump_regs (changes nothing), assert COND
  test.inc          unit tests: testcase "name" ... expect_eq rax, 5 ... endtest (nk test)
  simd.inc          cpu_has / cpu_require / cpu_name: SSE4.2, AVX2, AVX-512 ... present?
  ncurses.inc       ncurses externs and helpers: curses_start, mvprint, curses_key ...
  gtk.inc           GTK 3 + Cairo externs, GDK event offsets, g_signal_connect
  sdl2.inc          SDL2 externs, constants, event offsets, SDL_Rect
  game.inc          small 2D games on SDL2: window + frame loop, text drawing, sound effects
lib/                runtime routines behind io.inc / term_ansi.inc -> build/libnasmkit.a
examples/           hello, cat, wc, echo_server, ansi_demo, curses_demo, gtk_hello,
                    paint, sdl_demo, par, http_get, sha256sum
apps/todo/          a full-screen to-do list (3 source files, terminal)
apps/notes/         a GTK text editor (2 source files)
apps/snake/         a Snake game with SDL2 (3 source files)
apps/breakout/      Breakout with double-precision ball physics (3 source files)
apps/view/          a file viewer with search (ncurses, 3 source files)
apps/httpd/         a static-file web server: fork per connection, keep-alive, safe paths, -c config file
apps/dupes/         duplicate files: report, delete or hard-link (by a rule or by hand)
apps/nkdu/          where the disk space went, like ncdu: all cores, browse and delete (nkdu -h)
apps/ff/            "find files": ff [DIR...] [-name GLOB] [-type T] [-size N] [-maxdepth N]
apps/seek/          search files for text on all cores, like grep -rnF (seek -h)
templates/          starting points for new programs (see nknew)
course/             the programs of the 15-lesson course (docs/12 Course), each tested by make test
packaging/          the Debian package's control file (make deb)
bench/              assembly vs C++ vs Python on the same program: make bench;
                    seek vs GNU grep and ripgrep: make bench-seek
tests/              make test: everything, about 6 minutes (make audit: only the random-input checks and the docs programs)
tools/nk            one command: nk new / build / run / watch / test / debug / lint / doc NAME
tools/nkbuild       build one .asm file or a project (--static: runs on other machines)
tools/nkcheck       is everything installed? (names the Debian package of what is missing)
tools/nknew         new program from a template
tools/nkaddr        source line -> code address (breakpoints in edb)
tools/nktest        build and run test files (nk test)
tools/nklist        the machine code of every source line (offset, bytes, macro sizes); -e LINE: its expansion
tools/nkfmt         line up NASM source in columns (labels, .if levels, data, comments) without changing what it assembles
tools/nklint        warns where a register is read after a macro changed it, a struct field is
                    accessed with the wrong size or through a pointer to another struct (nkbuild runs it)
tools/nkerrors      clearer NASM messages about nasmkit macros (nkbuild runs it)
tools/nksizecheck   warns about memory operands without a size (nkbuild runs it)
tools/nkgdb         gdb set up for nasmkit: Intel syntax, -b breakpoints, nk-* commands
                    (nk-regs, nk-macro, nk-next, nk-why, nk-heap, nk-vec, nk-map ...)
tools/doccheck      check the docs vault against the code
tools/docindex      regenerate docs/09 Reference/Macro Index.md
docs/               the manual: an Obsidian vault
editor/lite-xl/     the Lite XL plugin
```

## Building

```sh
make                          # library + every example
tools/nkbuild prog.asm        # build any program -> ./build/prog next to it
make run-hello                # build and run examples/hello.asm
make test                     # build everything and check every layer
make audit                    # just the random-input checks and the docs programs (25 s)
tools/nknew --list            # templates: plain structured cli worker server terminal libc ncurses gtk sdl2 project
tools/nknew gtk ~/asm/paint   # creates ~/asm/paint.asm from the gtk template
```

`nkbuild` reads the source to decide how to link:

* `global _start` → `ld` (no libc). `global main` → `gcc -no-pie` (libc + C startup).
* `%include "ncurses.inc"` / `"gtk.inc"` / `"sdl2.inc"` (or `"game.inc"`) → adds that library's
  `pkg-config --libs` flags (and implies gcc).
* A comment line `; nk-libs: -lm` adds extra linker flags.
* Always assembles with `-g -F dwarf`, so debuggers show source lines.
* Skips the build when nothing changed: the binary is compared against the
  source, every file it actually `%include`s (tracked with `nasm -MD`),
  `libnasmkit.a` and `nkbuild` itself. `nkbuild -f` forces a rebuild.
* Before assembling, warns about unsized memory operands (nksizecheck) and
  registers read after a macro changed them (nklint; `NK_NO_LINT=1` turns it off).
* `nkbuild --static` links libc and ncurses programs statically, so they run
  on other Linux machines as they are.

## Writing programs

### Procedures and structured control flow

`proc.inc` gives assembly the shape of a structured language without hiding
the machine: every `.if` is one `cmp`/`test` plus one conditional jump.

```nasm
%include "proc.inc"
%include "io.inc"

proc classify, n                ; n arrives in rdi; [n] is its stack slot
    uses rbx                    ; callee-saved registers you change
    local count, buf:64         ; 8-byte variable, 64-byte buffer
    .if qword [n] < 0           ; signed;  u< u<= u> u>= are unsigned
        print_lit "negative", 10
    .elseif qword [n] == 0
        print_lit "zero", 10
    .else
        print_lit "positive", 10
    .endif
    return 0
endproc

    invoke classify, -5         ; procs use the C calling convention
```

Doubles compare with `f< f<= f> f>= f== f!=` (`.if xmm0 f< qword [limit]`),
NaN-safe like C.

Loops: `.while COND` ... `.endw`, `.repeat` ... `.until COND`, with
`.break` / `.continue` (optionally `.break rax == 0`). Conditions can be
joined with `&&` or `||`. Operators need spaces around them, and memory on
the left needs a size (`qword [x]`): mistakes stop the build with a message
saying what to fix. `tools/nknew structured prog` starts a program in this
style.

### Formatted output and strings

```nasm
%include "fmt.inc"
%include "str.inc"

    print "%-10s %5d  0x%08x\n", name, rax, rbx      ; one write() per call
    sprint buf, 64, "%.2f%%", qword [ratio]            ; into memory
    next_token cursor, delims                          ; rax = token, rdx = length
    print "token: %S\n", rax, rdx                     ; %S = pointer + length
```

`print` handles `%d %u %x %X %o %b %p %c %s %S %f %e` with C's flags,
widths and precision, and formats doubles exactly like C (the test suite
compares ~2000 random cases with C-style formatting on every run). It is
named `print`, not `printf`, so programs that use libc can still call
`printf`.

### Memory, collections, arguments

```nasm
%include "map.inc"
%include "args.inc"

_start:
    args_init                       ; first line: records argv / environment
    env_get "HOME"                  ; rax = value or 0
    mem_alloc 4096                  ; rax = block (no libc needed)
    map_init counts
    map_slotn counts, rax, rdx      ; key = pointer + length (e.g. a token)
    inc qword [rax]                 ; count it
```

### Projects with several files

```sh
nknew project ~/asm/myapp           # nkproject, src/, include/, Makefile
cd ~/asm/myapp && nkbuild .         # or F7 on any of its files in Lite XL
```

A header declares the shared functions with `extern` and every file
includes it, the defining file too (NASM then makes the definitions
global). `nkbuild` reassembles only what changed and links once.
`apps/todo` and `apps/notes` are complete programs built this way.

### Pure system calls

```nasm
%include "syscalls.inc"
section .text
global _start
_start:
    print_lit "Hello", 10
    sys_open path, O_RDONLY       ; rax = fd or -errno
    sys_exit 0
```

### Errors

System calls return `-errno` in `rax`. The io.inc helpers make checking cheap:

```nasm
    sys_open r15, O_RDONLY
    or_die "cannot open input"    ; -> "cannot open input: No such file or directory (errno 2)", exit 1
    mov rbx, rax

    sys_accept r12, 0, 0
    jerr .retry                   ; jump if rax is an error
```

`eprint_errno` prints the message for the error in `rax`, so a program can
report a failure and carry on (`examples/cat.asm` does that). `fail "msg"`
exits with a plain message. In a libc program these exit directly, so
buffered `printf` output that has not been flushed is lost.

### Files and lines

```nasm
%include "file.inc"
    read_file path                ; rax = data (NUL-terminated), rdx = size
    or_die "read"
    mov [cursor], rax
.line:
    next_line cursor              ; rax = line, rdx = length, rcx = 1 if it had a newline
    test rax, rax
    jz .done
    ...
    free_file r12                 ; (the pointer read_file returned)
```

`read_file` also handles files whose size reads as 0 (`/proc/...`): the buffer
grows with `mremap`. For stdin, pipes or huge files use the buffered reader:
`reader_init rd, STDIN` then `read_line rd` in a loop (`examples/wc.asm`).
`write_file path, buf, len` creates or truncates and writes everything.

### Macro arguments

Macro arguments follow the man-page order, and may be any 64-bit register,
immediate (signed 32-bit range), label, or 64-bit memory operand
(`qword [fd]`), in any combination: arguments go through the stack, so
`sys_write rsi, rdi, rdx` is safe. Narrower operands (`eax`, `ax`, `al`,
`dword [x]`) and immediates that do not fit are assembly errors.
Syscalls clobber `rax`, `rcx`, `r11` and the argument registers.

### C libraries

```nasm
%include "gtk.inc"
global main
cfunc main                        ; saves rbx, rbp, r12-r15 for you
    ccall gtk_init, 0, 0
    ...
    xor eax, eax
cret
```

`ccall` loads up to six integer/pointer arguments, aligns the stack to 16
bytes and zeroes `al`, so variadic functions such as `printf` work. Callbacks
you hand to C are ordinary `cfunc`s.

Things to watch for:

* Strings for C must be NUL-terminated: use `cstr name, "text"`. Syscalls take
  pointer + length; `cstr` also defines `name_len`.
* Library data symbols such as `stdscr` are pointers: pass `qword [stdscr]`.
* Double arguments use `ccallf FUNC, {int args}, {double args}`:

  ```nasm
  ccallf cairo_set_source_rgb, {r12}, {1.0, 0.5, 0.0}
  ccallf cairo_line_to, {r12}, {qword [rbx + Pt.x], qword [rbx + Pt.y]}
  cvtsi2sd xmm0, rax
  ccallf cairo_set_line_width, {r12}, {xmm0}
  ```

  A double can be a literal or `%define`d constant written with a decimal
  point (`3.0`, not `3`), an `xmm` register, or a `qword [...]` memory operand.
  Up to 8 doubles; `al` is set for variadic functions (`printf "%f"`); `r11`
  is used as scratch. A double result comes back in `xmm0`.
* Do not pass `rsp`-relative operands to macros (the argument pushes move `rsp`).

### Debugging and macros

Every nasmkit macro is declared `.nolist`, so the debug info for everything
a macro expands to points at the line that invoked it. Stepping over
`sys_write` in gdb/edb is one step on your own source line, not a trip
through `syscalls.inc`. (The trade-off: listing files, `nasm -l`, do not
show macro expansions.)

## Lite XL

The plugin is installed as a symlink:

```sh
ln -s ~/development/nasmkit/editor/lite-xl/nasmkit.lua ~/.config/lite-xl/plugins/
```

| Key | Command |
|---|---|
| **Build and run** | |
| F7 | build current file (saves first; on error jumps to the line) |
| Shift+F7 | show the last build's full output |
| F5 | build and run in a terminal |
| Shift+F5 | build and run with the output in a panel (exit status, time limit) |
| Ctrl+Shift+F5 | run the program again after every save (like `nk watch`) |
| F6 / Shift+F6 | run the tests of the file or project / only the test at the cursor; failed checks marked at their lines |
| F4 / Shift+F4 | next / previous error or warning (build, tests, live nklint) |
| **Find your way** | |
| F1 | the docs note for the macro or instruction under the cursor |
| F12 | go to the definition of a label, proc, macro, constant or struc |
| Shift+F12 | every use of the name under the cursor, in a panel |
| F2 | rename the name under the cursor in the program |
| Ctrl+Alt+G | search the project with seek (`-i`, `re:` for a pattern) |
| Ctrl+Alt+O | outline: jump to a proc/label/macro in the file |
| (mouse) | rest on a word: numbers in dec/hex/bin, struct field offset and size, what nklint knows about a register, a macro's syntax |
| **Write** | |
| Tab | expand a snippet (`proc`, `.if`, `testcase`, any macro name) |
| Ctrl+Alt+S | list the snippets |
| Ctrl+Alt+A | line up the file or the selection in columns (nkfmt) |
| Ctrl+Alt+N | new program from a template (pick template, then path) |
| Ctrl+Alt+M | machine code next to each line (offset, bytes, sizes) |
| Ctrl+Alt+E | what the line at the cursor expands to |
| **Debug** | |
| F8 | toggle a breakpoint (they follow edits and are kept between sessions) |
| Ctrl+Shift+F9 | debug in the editor: run to the breakpoints, registers, stack and call stack panel; again while it runs: pause |
| F10 / Shift+F10 | (debugging) step over a line / step into a call |
| F5 / Shift+F5 / Ctrl+Shift+F10 | (debugging) continue / stop / run to the cursor |
| F9 | build and open in edb |
| Shift+F9 | build and open nkgdb (gdb) in a terminal |

No key uses Ctrl+F1..F12 or Ctrl+Alt+L/F/T/D, which Xfce takes (workspaces, lock screen, file manager ...). All commands are also in the command palette (Ctrl+Shift+P, type `nasmkit`); see docs/01 Getting Started/Lite XL Workflow.md.

The plugin's default colour theme is **energy-green** (neon green on black);
a theme set in your `init.lua` takes precedence, and
`config.plugins.nasmkit = { theme = false }` turns it off.

Override defaults in `~/.config/lite-xl/init.lua`:

```lua
config.plugins.nasmkit = {
  root = "/home/you/development/nasmkit",
  terminal = { "kitty" },                -- program + args follow
}
```

## Tested with

NASM 3.01, GTK 3.24.52, SDL2 2.32 (sdl2-compat), ncurses 6.6, edb 1.3.0, gdb 18.1,
Lite XL 2.1.8, g++ 16.2, OpenSSL 3.6 (the benchmark). Debian, x86-64, December 2026.
Every push is tested on GitHub (Debian sid) by `.github/workflows/test.yml`. The Lite XL plugin tests run there too, headless, in the official 2.1.8 AppImage. ncurses, GTK 3 and SDL2 are optional: without one, `make` and `make test` skip the programs that need it.

## How fast is it?

`make bench` runs the duplicate finder written in assembly, C++ and Python
on the same data (see `docs/09 Reference/Benchmark - Assembly, C++ and Python.md`).
On a Ryzen 5 5600X: the assembly program is 32 KiB and needs nothing else
(C++: 50 KiB plus 13.6 MiB of libraries; Python: 22 MiB with the
interpreter), starts in 0.15 ms (C++ 0.89 ms, Python 9.7 ms), uses the
least memory, and its xxh64 runs at 17.1 GB/s (g++: 12.6 GB/s). On many
small files it is ahead of C++ (264 against 294 ms); on large amounts of
data assembly and C++ take the same time, because the kernel's copying
dominates; on all 12 threads assembly is also ahead on many small files
(69 against 120 ms), because it walks the folders on all cores too.
Python is 2-3 times slower with hashlib and 16 times with a hash written
in Python; its threads help only on large files.

`make bench-seek` runs the text search apps/seek against GNU grep and
ripgrep on a 1 GB source tree: seek 45 ms, ripgrep 61 ms, grep 939 ms
(results in bench/results/SEEK.md).

## License

MIT, see [LICENSE](LICENSE). Copyright (c) 2026 Ted Cason.
