---
tags: [getting-started, tools]
---
# Starting a Program with nknew

`tools/nknew` creates a new `.asm` file from one of the templates in `templates/`. Each template is a complete program that builds and runs as it is, with the includes, entry point and skeleton for one kind of program already in place.

## Usage

```sh
nknew --list                  # show the templates
nknew TEMPLATE FILE[.asm]     # create FILE.asm from TEMPLATE
nknew project DIR             # create a multi-file project in DIR
```

```text
$ nknew --list
cli        command-line tool: options, files as operands, a test file
gtk        GTK 3 window
libc       uses the C library (linked with gcc)
ncurses    ncurses program
plain      pure system calls, no libc (linked with ld)
sdl2       SDL2 window with a frame loop
server     a TCP server: worker threads take connections from a queue
structured structured program: procedures, .if/.while (no libc)
terminal   full-screen terminal program with ANSI escapes, no libc
worker     work spread over all CPU cores with parallel_for (no libc)
project    multi-file project: nkproject, src/, include/, Makefile
```

```text
$ nknew plain sub/demo
created: /home/you/asm/sub/demo.asm
$ nkbuild sub/demo.asm
...
built: /home/you/asm/sub/build/demo
$ sub/build/demo
Hello from demo
```

Rules:

- `.asm` is added if the name does not end in it.
- Missing directories are created (`sub/` above).
- An existing file is never overwritten.
- Every `{{NAME}}` in the template becomes the file's base name (`demo`). It appears in the header comment and in greetings and window titles.

| Situation | Output | Exit status |
|---|---|---|
| created | `created: /absolute/path.asm` | 0 |
| `--list` | the template list | 0 |
| wrong number of arguments | `usage: nknew TEMPLATE FILE.asm`, then the list | 1 |
| file exists | `nknew: sub/demo.asm already exists` | 1 |
| unknown template | `nknew: no template 'foo' (try --list)` | 2 |
| `project` into an existing directory | `nknew: DIR already exists` (DIR is the directory you named) | 1 |
| `project` with a name other than letters, digits, `_`, `-` | `nknew: project name 'bad name': use letters, digits, _ and -` | 2 |

The description in `--list` is the first line of the template file, after `; {{NAME}}.asm - `.

## The templates

All seven single-file templates and the project template are built by `make test` ([[Running the Tests]]), so they always assemble and link.

### plain

Pure system calls, no C library, linked with `ld`. Includes [[io.inc]] (and through it [[syscalls.inc]]). Empty `.data` and `.bss` sections are ready for your variables, and `argc`/`argv` are already loaded into `r12`/`r13`:

```nasm
; demo.asm - pure system calls, no libc (linked with ld)

%include "io.inc"

section .data

section .bss

section .text
global _start

_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv  (argv[i] = [r13 + i*8])

    print_lit "Hello from demo", 10

    sys_exit 0
```

Use it for command-line tools: file processing, sockets, processes. See [[Program Entry - _start vs main]] for the stack layout, [[Recipe - Process Command-Line Arguments]] for using `argv`.

### terminal

A full-screen terminal program without libraries, using [[term_ansi.inc]]. It switches to the alternate screen ([[term_alt_screen]]), clears it, hides the cursor, puts the terminal in raw mode ([[term_raw]]) and loops on [[read_key]] until `q` or end of input. On exit it restores everything ([[term_restore]], [[term_show_cursor]], [[term_main_screen]]). Linked with `ld`.

Start here for games and interactive tools in the terminal. See [[Recipe - Interactive Terminal Program]] and [[Example - ansi_demo]].

### libc

A `main` program linked with `gcc`, calling `printf`. Includes [[ccall.inc]] and [[io.inc]], declares `extern printf, puts`, and shows how `main` receives `argc` in `edi` and `argv` in `rsi`:

```nasm
cfunc main
    mov r12d, edi               ; argc
    mov r13, rsi                ; argv
    ccall printf, greeting, r12
    xor eax, eax                ; return 0
cret
```

Built and run as `greet`:

```text
$ ./build/greet one two
Hello from greet, argc = 3
```

Use it when you want any C library function: `printf`, `qsort`, `strtod`, the maths library. See [[Recipe - Call Any C Function]] and [[ccall]].

### ncurses

An [[ncurses.inc]] program: `initscr`, `cbreak`, `noecho`, `keypad` (note `qword [stdscr]`), cursor hidden, a title line, and a `getch` loop that ends on `q`. Linked with `gcc` and `-lncursesw`. See [[Example - curses_demo]].

### gtk

A [[gtk.inc]] window with a title (the program name), a default size of 400×300, a vertical box and a "Click me" button. Clicking the button calls the `on_click` callback, a [[cfunc]] that prints `clicked` with `g_print`. Closing the window ends `gtk_main` through the `destroy` signal ([[g_signal_connect]]). See [[Recipe - GTK Application]] and [[Example - gtk_hello]].

### sdl2

An [[sdl2.inc]] window (800×600, title = program name) with a renderer and a frame loop: poll events, quit on window close or Escape, clear to a dark colour, present, `SDL_Delay 16`. The `; draw here` comment marks where your drawing goes. See [[Recipe - SDL2 Game Loop]] and [[Example - sdl_demo]].

### structured

A no-libc program in [[proc.inc]] style. `_start` first calls [[crash_report]] (a crash prints file, line and callers, see [[debug.inc]]), then: a `count_down` procedure with a [[uses]] line and a [[while]] loop, a `run(argc, argv)` procedure called from `_start` with [[invoke]], an [[if]] on the argument count, and [[quit]] with `run`'s result as the exit status. A good starting point for anything bigger than a few lines.

```text
$ nknew structured demo
created: /home/you/asm/demo.asm
$ nkbuild demo.asm && ./build/demo x
...
demo: called with arguments
5 4 3 2 1
```

### cli

A command-line tool in the shape most tools have: an options table ([[opts.inc]]: `-q`, `-v`, `-h`/`--help` and `--version` for free, `missing operand` when no FILE is given), files as operands, an error message per file that cannot be read (and exit status 1), and the work in a procedure with arguments and a result, `count_lines`. `nknew` also creates `NAME_test.asm` with three tests of `count_lines` ([[test.inc]]): run them with `nk test NAME.asm`.

```text
$ nknew cli lines
created: /home/you/asm/lines.asm
created: /home/you/asm/lines_test.asm  (nk test runs it)
$ nk run lines.asm -- f.txt /etc/hostname nosuch
       3 f.txt
       1 /etc/hostname
lines: nosuch: No such file or directory
       4 total
```

### worker

Work spread over every CPU core with [[parallel_for]] ([[thread.inc]]): counting the primes below N in pieces of 100,000 numbers. Each piece counts on its own and adds its result to the shared total once, with [[atomic_add]]. Replace `piece` with your own work. See [[Recipe - Use All CPU Cores]].

```text
$ nk run primes.asm -- 2000000
148933 primes below 2000000, 12 threads, 28 ms
```

### server

A TCP server ([[net.inc]]): the main thread accepts connections and puts them into a work queue ([[queue_push]]); a pool of worker threads (`-j`, default 4) takes them ([[queue_pop]]) and serves each client: every line it sends comes back in capitals, with a 60-second idle limit. `-p PORT` (default 7000; 0 lets the system choose). Replace `serve` with your own protocol; [[Application - httpd]] shows a full one.

```text
$ nk run echoup.asm -- -p 7000 &
echoup: listening on port 7000 with 4 threads
$ nc localhost 7000
hello
HELLO
```

### project

`nknew project DIR` creates a directory instead of a file: `nkproject`, `src/main.asm`, `src/greet.asm`, `include/greet.inc`, `tests/greet_test.asm` (run with `nk test` or `make test`), a `Makefile` and a `.gitignore`. Its `_start` calls [[crash_report]] first. The project's name is the directory's name. Build it with `nkbuild DIR` (or `make` inside it). Everything about projects is in [[Multi-file Projects]].

## From Lite XL: Ctrl+Alt+N

The `nasmkit:new-program` command (Ctrl+Alt+N) runs `nknew` for you:

1. A **Template** prompt lists the templates from `nknew --list`, with their descriptions. Type to filter, pick one with the arrow keys, press Enter.
2. A **New TEMPLATE program (path)** prompt appears, pre-filled with the project directory and a `/`. Type a name. A relative path is taken relative to the project directory; `.asm` is added if missing.
3. The new file opens. Press F7 to build it, F5 to run it.

For the `project` template the path is the new project directory (no `.asm` is added); the directory is created and its `src/main.asm` opens. F7 in any of its files builds the whole project.

If `nknew` refuses (the file exists, for example), its message appears in the status bar as `nasmkit: nknew: ... already exists`. See [[Lite XL Workflow]].

## Adding your own template

Put a file `templates/NAME.asm` in nasmkit. Its first line must be `; {{NAME}}.asm - DESCRIPTION`, which is what `--list` and the Lite XL prompt show. Use `{{NAME}}` wherever the program's name should appear. `make test` will check that it builds. A file `templates/NAME_test.asm` next to it is copied as `PROGRAM_test.asm` along with it (and is not listed as a template of its own).

## See also
- [[Your First Program]]
- [[Building with nkbuild]]
- [[Lite XL Workflow]]
- [[Program Entry - _start vs main]]
