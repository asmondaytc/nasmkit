# nasmkit

x86-64 Linux assembly with NASM, without the busywork: macro libraries for
system calls, ANSI terminal control, ncurses, GTK 3 and SDL2, a one-command
build that picks the right linker and libraries, and a Lite XL plugin that
builds, runs and opens programs in edb or gdb.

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
  term_ansi.inc     ANSI colors/cursor/raw-mode macros (no libraries; includes io.inc)
  ccall.inc         ccall: C ABI calls with automatic stack alignment; cfunc/cret
  ncurses.inc       ncurses externs, colors, attributes, KEY_* codes
  gtk.inc           GTK 3 externs, constants, g_signal_connect
  sdl2.inc          SDL2 externs, constants, event offsets, SDL_Rect
lib/                runtime routines behind io.inc / term_ansi.inc -> build/libnasmkit.a
examples/           hello, cat, echo_server, ansi_demo, curses_demo, gtk_hello, sdl_demo
templates/          starting points for new programs (see nknew)
tests/              make test
tools/nkbuild       build one .asm file
tools/nknew         new program from a template
editor/lite-xl/     the Lite XL plugin
```

## Building

```sh
make                          # library + every example
tools/nkbuild prog.asm        # build any program -> ./build/prog next to it
make run-hello                # build and run examples/hello.asm
make test                     # build everything and check every layer
tools/nknew --list            # templates: plain terminal libc ncurses gtk sdl2
tools/nknew gtk ~/asm/paint   # creates ~/asm/paint.asm from the gtk template
```

`nkbuild` reads the source to decide how to link:

* `global _start` → `ld` (no libc). `global main` → `gcc -no-pie` (libc + C startup).
* `%include "ncurses.inc"` / `"gtk.inc"` / `"sdl2.inc"` → adds that library's
  `pkg-config --libs` flags (and implies gcc).
* A comment line `; nk-libs: -lm` adds extra linker flags.
* Always assembles with `-g -F dwarf`, so debuggers show source lines.

## Writing programs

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

### Macro arguments

Macro arguments follow the man-page order, and may be any 64-bit register,
immediate, label, or sized memory operand (`qword [fd]`), in any combination:
arguments go through the stack, so `sys_write rsi, rdi, rdx` is safe.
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
* Float arguments are not handled by `ccall`: load `xmm0`... yourself and use
  `ccall_raw`.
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
|-----|---------|
| F7 | build current file (saves first; on error jumps to the line) |
| F5 | build and run in a terminal |
| F9 | build and open in edb |
| Shift+F9 | build and open `gdb -tui` in a terminal |
| Ctrl+F7 | show the last build's full output |
| Ctrl+Alt+N | new program from a template (pick template, then path) |

Override defaults in `~/.config/lite-xl/init.lua`:

```lua
config.plugins.nasmkit = {
  root = "/home/you/development/nasmkit",
  terminal = { "kitty" },                -- program + args follow
}
```

## Tested with

NASM 3.01, GTK 3.24.52, SDL2 2.32 (sdl2-compat), ncurses 6.6, edb 1.3.0,
Lite XL 2.1.8. Debian, x86-64, December 2026.
