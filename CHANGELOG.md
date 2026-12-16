# Changelog

## Unreleased

- **CI**: the Lite XL plugin tests now run on GitHub too (lua5.4 and the official Lite XL 2.1.8 addons AppImage, pinned and SHA-256 checked); when they skip, `make test` says why.
- **ncurses, GTK 3 and SDL2 are optional**: without one, `make` builds everything else (`skipping examples/NAME: no LIB`), `make apps`/`install`/`deb` leave out what needs it, and `make test` skips those programs' checks with the reason instead of failing.
- **Lite XL**: nklint as you type: about 0.7 s after you stop typing, the unsaved text of a `.asm`/`.inc` file is checked and its warnings (registers and sizes) show as yellow marks next to the build's; `nasmkit:toggle-live-lint`, settings `live_lint`, `live_lint_delay`. nklint: `--stdin FILE`. Run on save is driven by the build-finished hook instead of a log message; run in the output panel moved from Ctrl+F5 (an Xfce workspace key) to Shift+F5.
- **nklint checks sizes**: a memory access that does not fit the struct field or data label it addresses is reported, the biggest safety gap left compared with C: 8 bytes written into a 1-byte field (overwriting the next one), part of a field written or read, a macro argument (always 8 bytes) from a smaller field, a `dd` variable read as a qword. Fields come from `struc` definitions in the file and its includes (the kit's too); sizes from size words, registers and instructions. `--no-sizes` turns it off. It found a doc example reading 4 bytes past a variable (fixed).
- **Lite XL**: F2 rename and Shift+F12 references without an nkproject cover only the file, what it %includes, and the files sharing the include that defines the name (no longer every program in the folder and its subfolders); the F2 prompt names the files that are not open (written to disk). Project search finds seek as the kit's bin/seek, then apps/seek/build/seek, then seek on the PATH, and reports "seek not found" or a failure to start as an error instead of 0 results; its key is now Ctrl+Alt+G (Ctrl+Alt+F opens Xfce's file manager).
- **Lite XL**: hover box (numbers in dec/hex/bin/char, Struct.field offset and size, register state from nklint, label/proc definitions, macro syntax), Shift+F12 find references, F2 rename across the project (whole words, never in strings or comments, undo per file), Ctrl+Alt+F project search with seek. **nklint --state FILE LINE [REG]**: what is known about each register before a line; a conditional `.break`/`.continue` no longer stops the checking of the rest of the loop body.
- **nkfmt**: a column formatter for NASM source (labels, .if levels, data runs, comments at column 40; `; nkfmt: off/on`; -i, --check); never changes what NASM assembles (checked on every file of the kit). **Lite XL**: Ctrl+Alt+A formats the file or the selection, Tab expands snippets (proc, .if, testcase, every nasmkit macro with its arguments as tab stops, your own in nasmkit_snippets.lua), Ctrl+Alt+S lists them.
- **Lite XL**: a debugger in the editor on gdb/MI: Ctrl+Shift+F9 builds and runs to the F8 breakpoints (also set live; synced again before every resume, so they follow edits), the current line marked, a registers panel (registers, decoded flags, change marks, stack, xmm0-xmm3, the call stack: double-click a frame), F10 step over a line (a macro line is one step), Shift+F10 step into, Ctrl+Shift+F10 run to the caret, F5 continue, Shift+F5 stop, Ctrl+Shift+F9 again pauses a running program (an endless loop) where it is, with a hint in library code or a system call; `nasmkit:debug-step-out`, a memory view (`nasmkit:debug-memory`: `rsp`, `msg`, `[rbx+8]`, `qword [x]`; bytes and ASCII or qwords, refreshed at every stop), conditional breakpoints (`nasmkit:debug-breakpoint-condition`: `rcx == 3`); a crash is explained (nk-why), the exit status shown. Outside a session F5 and Shift+F5 run the program as before. nkgdb.py: nk-why and nk-next work under gdb/MI.
- **Lite XL**: machine code next to the source (Ctrl+Alt+L: offset and bytes per line, a macro's total size, proc size in the status bar) and macro expansion (Ctrl+Alt+E: the instructions a line becomes); new `tools/nklist` prints the same from NASM's listing (`nklist FILE`, `nklist -e LINE FILE`), checked against objdump.
- **Lite XL**: F6 runs the tests of the current file or project and marks every failed check at its line with its values (crashes and timeouts at the testcase); Shift+F6 runs the test at the caret; Shift+F5 runs a program with its output, exit status and run time in a panel (time limit, arguments); Ctrl+Shift+F5 runs it after each build on save ([[Lite XL - Tests and Output]] in the docs).
- **opts.inc**: optional values, GNU style (`opt_optional VALUE` after an option: `--color[=WHEN]`, `-c[WHEN]`; alone it gets VALUE, a value only attached; the help shows the brackets).
- **opts.inc**: negative numbers in `opt_number` when MIN < 0 (`-o -5`, `--offset=-5`, `-o-5`, `+5`; signed ranges, `OPTS_INT_MIN`/`OPTS_INT_MAX`, "at least"/"at most" messages); `-5` alone is still an option, as with GNU getopt.
- **opts.inc**: subcommands (`opts_command NAME, TABLE, HELP`, like `git commit -m X`): global options before the command, each command with its own table (options, operands, `prog CMD -h`), `prog -h` lists the commands, nesting; `opts_parse` returns the table used in `rcx` and the number chosen in `NkOpts.command`.
- **opts.inc**: `opt_size` takes the units in either case (`1m` = `1M`, `2g`, `1t`), as dupes did before it used opts.inc.
- **regex.inc**: no more known differences from Python's `re`. `$` (without `REGEX_MULTILINE`) also matches just before a final `\n` (`\Z`: only the very end; `regex_find_line` is unchanged). Loops around something that can match empty (`(a?)*`, `(|a)+`, `(a*)*`, `(?:\b|a){2,5}`) follow Python's rule: an optional iteration that took no byte is the last one; groups and spans now agree with Python. Still linear time. `(?:^)*` compiles, as in Python.
- **httpd**: every answer is built in growing buffers (buf.inc) and sent with one send; the log line too, never cut. Directory listings have no limits any more (before: silently cut at 4096 entries or a 1 MiB page); names sorted with vec_sort_unstable; ~3 MB less .bss.
- **httpd**: options with opts.inc: long names (`--port`, `--bind`, `--timeout`), `-h`, and new `--no-listing`, `-l`/`--log FILE`, `-q`/`--quiet`. A usage mistake is now named before the usage line (exit 2).
- **httpd -c FILE / --config FILE**: settings from an INI file (ini.inc): port, bind, root (relative to the file), timeout, listing, log (yes/no/FILE); the command line wins; unknown keys warn with FILE:LINE, bad values stop with FILE:LINE and the key (exit 2). See `apps/httpd/httpd.ini.example`.
- **ini.inc**: `ini_at` also returns the key's line number in r8 (for "FILE:LINE: unknown key" messages).
- **nklint** follows loops and jumps written by hand (`jmp`, `jcc`, `loop`): a label reached only by jumps gets their states; lines continued with `\` are one statement; a `print`'s byte count read on purpose is no longer flagged. It found three more real bugs in the docs' examples (fixed: `sys_lseek` printed the length of its message, `if`'s signed example and a recipe relied on luck).
- **test.inc**: programs that use the C library (`main`) can be tested too: the runner's `_start` is weak and it is also a `main`; `printf` output is flushed before each test's result. nkbuild finds `global main` (and layer includes) also in program files a source `%include`s.
- **dupes**: options from an opts.inc table (main.asm 469 -> 266 lines); every option has a long name (`--min-size`, `--name`, `--depth`, `--jobs`, `--keep`, `--prefer`, `--delete`, `--link`, `--interactive` ...), `-h` in the standard layout, and mistakes say what is wrong (`dupes: -D, -i and -L do not mix`) before the usage line.
- **seek**: its output goes through buf.inc (47 lines shorter, 64 KiB less stack per thread).
## 0.3.0 - 2026-12-16

### New layers
- **thread.inc**: threads without libc (`thread_start`, `thread_join`; each thread with a guard page and its own signal stack, so a crash in a thread is still reported), a futex mutex, atomic operations, `cpu_count`, `parallel_for` to spread work over all cores, condition variables (`cond_wait`, `cond_signal`, `cond_broadcast`) and a work queue (`queue_init` ... `queue_pop`, `queue_done`, `queue_close`) that knows when work that feeds itself, like a tree walk, is finished. The heap locks itself once a second thread exists (no cost before); `vec_sort`, `print` and the number printers are safe from several threads.
- **opts.inc**: command-line options from a table (`opts_begin` ... `opt_flag`, `opt_count`, `opt_number`, `opt_size`, `opt_string`, `opt_list`, `opt_choice`, `opt_call` ... `opts_end`, then `opts_parse`): grouped short options, `-j4`/`--jobs=4`/`--jobs 4`, shortened long names, `--`, options anywhere (or POSIX order, or `find` style), automatic `-h`/`--help` and `--version`, GNU-style messages with the usage line.
- **regex.inc**: regular expressions without libc (grep -E / Python re syntax on bytes: classes, \d \w \s \b, anchors, multiline, case-insensitive, counts, lazy quantifiers, groups). A Pike VM with leftmost-first matching like Python, so no backtracking: `(a*)*b` on 50 KB takes milliseconds. `regex_find_line` jumps to the required text with `mem_find` and tests lines with a lazy DFA. One compiled regex can be used by many threads at once.
- **test.inc**: unit tests for your own programs: `testcase "name"` ... `endtest`, checks `expect_eq/ne/lt/le/gt/ge/ult/ule/true/false/str/mem` that keep every register and print the line and both values when they fail; every test in its own process (a crash or an endless loop fails only that test).
- **buf.inc**: a growable byte buffer (string builder): `buf_str`, `buf_add`, `buf_byte`, numbers, `buf_print` (print's formatter writing straight into the buffer, never cut), `buf_write`/`buf_flush` (short writes and signals handled), `buf_cstr`, `buf_reserve`/`buf_commit` for direct writes.
- **ini.inc**: read INI configuration files: `ini_load`/`ini_parse` (bad lines reported with their number), `ini_get`, `ini_get_num`, `ini_get_bool` with defaults, `ini_count`/`ini_at` to walk all keys.
- **dir.inc**: `dir_walk_parallel` walks a directory tree on all cores, with the same callback and results as `dir_walk`.
- **str.inc**: searching memory with SIMD: `mem_find`, `mem_find_nocase`, `mem_chr`, `mem_rchr`, `mem_count`; AVX2 when the CPU has it, else SSE2.

### Tools
- **nk**: one command for everything: `nk new`, `nk build`, `nk run [-- ARGS]`, `nk watch` (build and run again on every save), `nk test`, `nk debug`, `nk lint`, `nk doc NAME` (the notes in the terminal; `-s WORD` searches).
- **nklint**: nkbuild warns where a register is read after a macro, `call` or `syscall` changed it, the most common bug in nasmkit programs, also through `.if` branches and loops. It found two real bugs in apps/snake and five lucky reads in tests, lessons and notes (all fixed).
- **Clearer build errors**: nkbuild explains mistakes with macros: "`sys_write` takes 3 arguments, not 2:  sys_write FD, BUF, COUNT", "did you mean `print_udec`?", "is %include "syscalls.inc" missing?", "use == to compare" in `.if`. A wrong number of macro arguments is now an error (NASM only warned, and a macro without arguments silently became a label).
- **nktest** (`nk test`): builds and runs test files for single files, folders and projects; new projects come with `tests/` and `make test`.
- **Lite XL**: the status bar shows the syntax of the macro on the caret's line (`str_eq A, B`); nklint's warnings are underlined like the others.
- **Templates**: `cli` (options table, files, error per file, and a test file made with it), `worker` (parallel_for over all cores), `server` (TCP, a thread pool fed by the work queue); `nknew` copies a template's `_test` file along.
- **Installed commands**: `make install` and the Debian package also install the programs `seek`, `ff`, `dupes` and `nkview` (apps/view), and the tools `nk`, `nktest`, `nklint`, `nkerrors`.
- `proc` refuses an argument (and `local` a local) named `byte`, `word`, `dword` or `qword` (it broke every `byte [...]` inside the proc).

### Programs
- **apps/seek**: search files for text on all cores, like `grep -rnF`, or for a regular expression with `-E` (`grep -rnE`): faster than ripgrep and 12-28 times faster than GNU grep on a 1 GB source tree; with `-j 1` the same output as grep, byte for byte. `make bench-seek` measures it.
- **apps/dupes**: hashing, comparing and the folder walk on all cores (`-j N`): 2-3.7 times faster.
- **apps/ff** and **apps/seek** read their options with opts.inc (also long names; ~100 lines shorter each).

### Faster
- **The heap**: small blocks come from one reserved address area, so `mem_free` checks a pointer with two comparisons instead of a system call: a small `mem_alloc` + `mem_free` pair went from about 600 ns to 21 ns.
- **The benchmark** has an "all cores" section: assembly and C++ with threads, Python with threads and with processes.

### Fixes
- apps/snake stored a sound's result as the last score and passed `--shot`'s step count in a register a macro had changed (found by nklint).
- `dump_regs` uses its own stack buffer (safe from threads).

## 0.2.0 - 2026-12-16

### New layers
- **dir.inc**: read directories, walk whole trees with a callback, join and split paths, file type and size, shell patterns (`glob_match`, as `fnmatch`).
- **spawn.inc**: run other programs: `run`, `run_cmd`, `run_shell`, output capture, input, pipes, background jobs, waiting with time limits; `PATH` search like a shell, no leaked file descriptors.
- **net.inc**: TCP without libc: IPv4 addresses, name lookup (hosts file, then a real DNS query), connect and listen with timeouts, reliable send and receive.
- **hash.inc**: xxHash64 (about 16 GB/s) and SHA-256 (with the CPU's SHA instructions when present), on memory, streams and files.
- **simd.inc**: `cpu_has`, `cpu_require`, `cpu_name` for 30 CPU features.
- **ncurses.inc** helpers: `curses_start` / `curses_end` (the terminal comes back after `die`, `fail` and crashes), `mvprint`, `curses_color`, `curses_key`, `curses_size`.
- **str.inc**: `utf8_decode`, `char_width`, `str_width` (terminal columns, from Unicode 16 data).
- **vec.inc**: `vec_sort` (stable; as fast as C's `qsort`) and `vec_sort_unstable` (in place, no memory).
- **syscalls.inc**: 31 more system calls (epoll, waitid, pread/pwrite, readv/writev, mprotect, madvise, mremap, getrandom, clock_nanosleep, link, the `*at` calls ...).

### New programs
- **apps/dupes**: a duplicate-file finder: report, delete or hard-link the copies, by a rule or chosen by hand on a full screen; a plan, a question, and a last check before anything is removed.
- **apps/view**: a file viewer with search and highlighting (ncurses).
- **apps/ff**: a small `find`. **apps/httpd**: a static-file web server.
- Examples: `par` (parallel job runner), `http_get`, `sha256sum`.

### Tools
- **nkgdb**: gdb with nasmkit commands (registers with changes marked, macro listings, heap blocks, Vec and Map contents, crash explanations).
- **nkaddr**: source line to code address (breakpoints in edb); F9 in Lite XL copies them.
- **nkbuild --static**; layers found through your own include files; a too-large constant is an error.
- **make deb**: a Debian package. **make bench**: assembly vs C++ vs Python.
- **Lite XL**: errors and warnings marked in the code (F4 / Shift+F4), build on save.

### Safer memory
- Big blocks never reuse an address: a double free is always caught, use after free and overruns crash at the faulty line.
- Freed small blocks wait in a holding area: double frees and writes after free are reported.
- `NK_HEAP_DEBUG=1`: every block on its own pages, every memory bug stops at its line.

### Course and documentation
- Lesson 13 (full-screen programs with ncurses) and lesson 14 (SIMD); 103 tested course programs.
- A benchmark write-up: the same program in assembly, C++ and Python.
- 570+ notes; every macro documented, every complete program in the docs built by the tests.

### Fixes
- An audit fixed: `proc` names not released at `endproc`, constants named like registers missed by the size check, map tables growing without limit, dates before 1970, `term_read_line` with size 0, crash reports with a garbage `rbp`, incremental builds in paths with spaces, and more.
- `proc` now refuses argument and local names that are instructions (`cmp`, `test` ...) or segment registers.

### Tests
- `make test`: about 350 checks, including fuzzing against Python models, an ABI checker for the library, the full-screen programs driven through tmux, and every program in the docs.

## 0.1.0 - 2026-12-15

The first version: the macro layers (system calls, printing and formatting, strings, files, heap, vectors, maps, `proc` and structured control flow, the terminal, ncurses, GTK 3, SDL2, games), `nkbuild` and `nknew`, the Lite XL plugin and theme, crash reports with source lines, the applications todo, notes, Snake and Breakout, a 12-lesson course, the Obsidian manual, `make install`.
