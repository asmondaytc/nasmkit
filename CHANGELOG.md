# Changelog

## Unreleased

## 0.5.0 - 2026-12-17

### Programs
- **nkdu** (new): where has the disk space gone? Like ncdu: reads the tree on all cores with a progress line, counts hard links once and never follows symbolic links (`-x`, `-s`, `-e GLOB`, `--apparent-size`); a full-screen browser, biggest first, that deletes after a question (like `rm -r`, never across file systems), or a tab-separated report with `-o`. Installed as `nkdu`.
- **nkdu**: the scan takes each directory's node from the walk (no path map, no global lock) and stats relative to the open directory: `/usr/share` (645,000 entries) in about 515 ms instead of 690; deleting uses `remove_tree` (133 lines down to 50).
- **nkdu** uses the new kit helpers instead of its own (`struc Stat`, `local st:Stat_size`, `fmt_size`, `errno_str`, `is_tty`, `curses_addn`/`curses_addn_tail`/`curses_fill`): 1424 lines down to 1281. That also fixes a selected name that ended exactly at the right edge: the reverse-video bar ran on into the next row.
- **dupes**: uses `Stat` and `fmt_size`; a size just under a unit (1023.95 KiB and up) shows as `1.0 MiB`, not `1024.0 KiB`.
- **view** draws with the new helpers (its own cutting code is gone); a long file name in the status line ends in `…`.

### Layers
- **dir.inc: tree walks that build something**: the walk callback gets a 5th argument, an `NkWalkEntry`: the entry's name, the directory the walk has open (`fstatat(dirfd, name)` without a second path lookup), and a value per directory: what a directory's call stores in `.data` comes back as `.parent` in the calls of everything in it (with `dir_walk_parallel`, safe without a lock). With the flag `WALK_POST`, each directory gets an after call once everything below it is done (in `dir_walk_parallel`, on whichever thread finishes last). Old callbacks work unchanged.
- **remove_tree PATH [, REMOVE_XDEV]**: `rm -r` without libc: never follows a symbolic link, removes everything relative to the directory it is in (`O_NOFOLLOW`, `unlinkat`), refuses `""`, `/`, `.` and `..`, goes on after a failure and returns the first `-errno` and the number of entries left; `REMOVE_XDEV` stays on one file system.
- **syscalls.inc**: `struc Stat`, the whole `struct stat` with each field's real size (`[rbx + Stat.st_size]`, `Stat_size`), so nklint checks stat accesses too; `S_IFMT`, `S_IFREG` … `S_IFBLK`; `stat_type ST` gives the `DT_*` type. `STAT_SIZE`, `st_mode`, `st_size` still work.
- **proc.inc**: `local st:Stat_size`, `items:Item_size * 4`: struc sizes work as local sizes, also for a struc defined further down (the same code for numeric sizes: every kit source assembles to identical bytes).
- **io.inc**: `errno_str ERR`, the text of an error (`-errno` or `errno`) for messages of your own; `is_tty FD`.
- **fmt.inc, buf.inc**: `fmt_size BUF, BYTES` and `buf_size B, BYTES`: sizes for people (`1023 B`, `4.5 KiB`, `1.0 MiB` … `16.0 EiB`).
- **ncurses.inc: text cut to columns**: `curses_addn TEXT, COLS` draws text cut to a number of columns with wide characters done right (CJK and emoji 2 columns, combining accents 0, a wide character that does not fit never half-drawn, control characters and broken UTF-8 as `?`); `curses_addn_dots` ends a cut text in `…`, `curses_addn_tail` keeps its end (paths), `curses_addspan PTR, LEN, SKIP, COLS` scrolls sideways and draws a line in pieces of different colors. `curses_pad N` and `curses_fill` (spaces to the right edge in the current colors; nothing after text that already reached the edge), `curses_print FMT, args` (mvprint at the cursor).
- **Smaller programs that print**: `buf_print`'s routine moved to its own file (`lib/fmtbuf.asm`; the formatter calls back through the sink), so `print` alone no longer links the buffer, heap, string and mutex code: a program that prints is about 2.4 KB of code instead of 10.6 KB, and no longer reserves the heap's 513 KB of `.bss`.

### Checking programs
- **nklint knows what registers point to**: a field of one struct used through a pointer to another is reported (`rbx points to an Item (line 29), but File.state is a field of File`). Types come from `mem_alloc X_size`, `vec_init`/`vec_at`, `lea` of a struct variable or array, copies and `X_size` steps, nested structs, pointer fields commented `; Node*`, and comments like `; rbx: File*` or `; it: Item*` on a proc's arguments.
- **nklint: a result that is not there**: rax read after `invoke`/`call`/`ccall` of a proc of the program that leaves nothing in rax on every path, and rax read as the buffer after `sprint rax, ...` (it is the length). Both bugs met while writing nkdu were of this kind. Macro bodies no longer run into each other, and data labels inside a proc are not code; the library itself is now checked too (12 deliberate 4-byte reads in lib/regex.asm marked `dword`).

### Course and documentation
- **Course, lesson 15 "The Everyday Loop"**: write a procedure and its tests (`nk test`, F6), let nklint find a clobbered register and a struct field written with the wrong size, step through the remaining bug in the editor's debugger, keep `nk watch` running; three exercises with tested solutions. The earlier lessons now mention `nk run`/`nk debug` and nklint's register and size checks; 111 tested course programs.
- **Documentation audit**: every macro note, layer note, library routine, constant table, concept note, tool, application, editor feature, lesson and recipe was compared with the code and corrected where it had fallen behind (about 270 files): exact Clobbers/Result lines (nklint reads them), the heap's internals, the full library routine list, the Lite XL settings and commands, recipes using the newer helpers (`Stat`, `fmt_size`, `errno_str`, `remove_tree`, `curses_addn`), real example output throughout.
- Fixes found by it: nklint now reads "the `xmm` registers" in a Clobbers line (sha256, sound_tone ... were taken to keep xmm); `nklint` on a missing file is a message and exit status 2, not a traceback; `nk test PROJECT` run from another folder used that folder's source patterns; `nk_sound_load` did not check its allocations; snake's usage line lacked `--title-shot`.
- **Docs**: map.inc is not thread-safe (a lock, or a map per thread merged after); thread.inc works in `main` programs as long as its threads run only kit code (tested).

## 0.4.0 - 2026-12-17

### The editor (Lite XL)
The plugin now loads feature files (`editor/lite-xl/nasmkit/*.lua`) from the kit; `nasmkit.lua` is still the one file you link.
- **Tests and output**: F6 runs the tests of the file or project and marks every failed check at its line with both values (crashes and timeouts at the testcase); Shift+F6 runs the test at the caret. Shift+F5 runs the program with its output, exit status and run time in a panel (time limit, arguments); Ctrl+Shift+F5 runs it after every build on save.
- **A debugger in the editor** (gdb/MI): Ctrl+Shift+F9 runs to the F8 breakpoints with the current line marked and a registers panel (decoded flags, change marks, stack, xmm0-xmm3, the call stack); F10 / Shift+F10 step over a line (a macro line is one step) / into a call, Ctrl+Shift+F10 runs to the caret, F5 continues, Shift+F5 stops, Ctrl+Shift+F9 again pauses a running program; a memory view, conditional breakpoints (`rcx == 3`), step out; a crash is explained (nk-why).
- **Symbols**: a hover box (numbers in dec/hex/bin/char, struct field offset and size, what nklint knows about a register, where a label is defined, a macro's syntax); Shift+F12 every use of a name; F2 rename (in the program only: the nkproject, or the file and what it includes; whole words, never in strings or comments); Ctrl+Alt+G project search with seek.
- **Machine code**: Ctrl+Alt+M shows each line's offset and bytes next to it (a macro's total size, the proc's size in the status bar); Ctrl+Alt+E shows what a line expands to.
- **Writing**: Ctrl+Alt+A lines the code up (nkfmt); Tab expands snippets (proc, .if, testcase, every macro with its arguments as tab stops, your own in nasmkit_snippets.lua); Ctrl+Alt+S lists them.
- **Live nklint**: warnings (registers and sizes) appear while you type, before you save.
- **Breakpoints** follow your edits and are kept between sessions.
- **Fixes**: output panels are read-only for every kind of edit, Enter opens a line; F12 finds `msg db "hello"` and the `.loop` of the current procedure; F7 on a project's `.inc` builds the project; run on save uses a build-finished hook, not a log message.
- **Keys that Xfce takes moved**: Xfce uses Ctrl+F1..F12 (workspaces), Ctrl+Alt+L (lock) and Ctrl+Alt+F (file manager), so the build log is now Shift+F7, the machine code Ctrl+Alt+M, the search Ctrl+Alt+G.

### Checking programs
- **nklint checks sizes**: a memory access that does not fit the struct field or data label it addresses: 8 bytes written into a 1-byte field (overwriting the next), part of a field written or read, a macro argument (always 8 bytes) from a smaller field, a `dd` read as a qword. Fields come from `struc` definitions in the file and its includes (the kit's too). It found a doc example reading past a variable.
- **nklint** follows loops and jumps written by hand, reads lines continued with `\`, takes unsaved text (`--stdin FILE`), and tells what it knows about a register at a line (`--state`). It found three more doc examples that relied on luck.
- **test.inc**: programs that use the C library (`main`) can be tested too.

### Tools and layers
- **nkfmt**: lines NASM source up in columns; never changes what NASM assembles (checked on every file of the kit).
- **nklist**: the machine code of every source line, or what a line expands to.
- **opts.inc**: optional values (`--color[=WHEN]`), negative numbers, subcommands (`prog cmd -x`), size units in either case.
- **regex.inc**: no more known differences from Python's `re` (`$` before a final newline, loops around empty matches).
- **ini.inc**: `ini_at` also gives the key's line number.

### Programs
- **httpd**: answers built in buffers and sent in one piece; directory listings no longer cut at 4096 entries or 1 MiB; options with opts.inc; a configuration file (`-c FILE`).
- **dupes**: options from an opts.inc table, long names for everything.
- **seek**: output through buf.inc.

### Fixes
- `nklint`, `nkerrors` and `nklist` run as installed commands (`make install`, the Debian package) did not find the kit: they did not follow their link (since 0.3.0). The package and install checks now run them that way.

### Building and testing
- **ncurses, GTK 3 and SDL2 are optional**: without one, `make` and `make test` skip the programs that need it, with the reason.
- **GitHub** runs the editor tests too (the official Lite XL 2.1.8 AppImage, pinned and checksum-verified).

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
