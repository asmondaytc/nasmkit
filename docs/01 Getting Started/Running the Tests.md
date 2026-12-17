---
tags: [getting-started, tests]
---
# Running the Tests

`make test` builds everything and checks every layer of nasmkit against known results. Run it after installing, after a system upgrade, and after any change to `include/`, `lib/`, `tools/` or `templates/`. It takes about 6 minutes on a 6-core machine (much of it the full-screen programs, which are driven at typing speed, the Lite XL plugin tests and the random-input checks). `make audit` runs only the random-input checks and the docs programs (about 25 seconds).

```sh
cd ~/development/nasmkit
make test            # the same as tests/run.sh
```

The output is one line per check, grouped, then a summary. The exit status is 0 only if nothing failed.

```text
== build
  PASS  make + nkbuild
== templates
  PASS  template gtk builds
  PASS  template libc builds
  ...
== documentation
  PASS  docs: every macro has a note, links resolve

857 passed, 0 failed, 0 skipped
```

A failing check prints `FAIL`, then the details (a diff, the program's output, or an exit code) indented underneath.

## What each group checks

| Group | Check | How |
|---|---|---|
| **build** | make + nkbuild | `make all` (library + all examples), then `nkbuild` on every `tests/*_test.asm`. If this fails, the run stops. A program that needs a library that is not installed is skipped (see [[#Optional libraries and skipped checks]]) |
| **templates** | template NAME builds | every file in `templates/` is turned into a program with `nknew` in a temporary directory and built with `nkbuild` |
| | template name substitution | the `plain` template, created as `t_plain`, prints `Hello from t_plain` |
| **io / syscalls** | number/string formatting | `tests/fmt_test` output equals `tests/fmt_test.expected`: [[print_udec]], [[print_sdec]], [[print_hex]] with widths, [[strlen]], [[parse_udec]], arguments passed in "crossed" registers |
| | errno messages | its stderr is exactly `No such file or directory` and `close: Bad file descriptor (errno 9)`: [[eprint_errno]] and [[or_die]] |
| | or_die exit status | `or_die` exits with status 1 |
| | ccallf double arguments | `tests/ccallf_test` (linked with `-lm`) passes doubles in every accepted form (xmm register, `qword [mem]`, literal, negated `%define`) to `printf` and `pow`: [[ccallf]] |
| **proc and control flow** | proc/local/uses/.if/.while/.repeat | `tests/proc_test` output equals `tests/proc_test.expected`: six arguments, recursion, `.if`/`.elseif`/`.else` with signed and unsigned operators, `&&`, `\|\|`, flag names, nested `.repeat`/`.while` with `.break`, buffers and their alignment, [[uses]] keeping `rbx`/`r15`, and names removed at `endproc` (a global `count` and a label named like an argument work afterwards). See [[proc.inc]]. |
| | float conditions (216 cases incl. NaN, -0.0, inf) | `tests/fcond_test` evaluates `f<` `f<=` `f>` `f>=` `f==` `f!=` in `.if` and `.while` for every pair of 1, 2, -0.0, 0.0, NaN and infinity; the output must match IEEE rules (`tests/fcond_test.expected`, made with Python) |
| | proc as a C callback (qsort) | `tests/proc_c_test` sorts an array with libc's `qsort`, calling a [[proc]] as the comparator |
| **formatting and strings** | print/sprint conversions, widths, flags | `tests/print_test` output equals `tests/print_test.expected`: every [[print]] conversion, width/flag/precision, `%S`, the `(missing arg)` marker, [[sprint]] with and without truncation, arguments in the registers the macro itself uses |
| | print matches C formatting on N random cases | `tests/fmt_compare.py` generates about 2000 random integer and double cases with a fresh seed, `nkbuild` assembles them, and the output must equal Python's `%` formatting (C's rules) byte for byte; N is the number of cases |
| | str.inc functions | `tests/str_test` output equals `tests/str_test.expected`: every [[str.inc]] macro, including cut copies, overlapping [[mem_copy]], [[next_token]] with empty fields and [[parse_hex]] with a prefix |
| **debug, random, time** | dump_regs preserves registers/flags; assert | `tests/debug_test`: [[dump_regs]] between a `cmp` and a `jb` must leave every register and the flags unchanged; two [[assert]]s pass, the third must print `assertion failed: rbx > 7` and exit with 134 |
| | rand matches xoshiro256** reference | with [[rand_seed]] `12345`, the first two [[rand]] values must be `be6a36374160d49b` and `214aaa0637a688c6` (computed by a Python reference) |
| | rand_range is uniform (600000 dice) | 600 000 [[rand_range]] `6` rolls: every face within 2000 of 100 000 |
| | time_format/time_split match Python on 313 dates (years 1 to 9999) | 200 random times from 1970 to 9999, 100 before 1970 (back to the year 1) and 13 fixed edge cases (leap days, 2100, 1900, the first second of the year 1, a second before 1970) formatted with [[time_format]] and split with [[time_split]], compared with Python's `datetime` |
| | crash report: segv | `tests/crash_test segv`: a null pointer three procs deep; the report must name `SIGSEGV ... at address 0x0`, `crash_test.asm:11 in find_item` with its source line, the callers `lookup`, `run`, `_start`; exit status 139 ([[crash_report]]) |
| | crash report: fpe | `crash_test fpe`: division by zero in `divide`, called from `run`; status 136 |
| | crash report: stack | `crash_test stack`: endless recursion; the report runs on its own stack, collapses the repeats (`the same call`) and says `more callers not shown`; status 139 |
| | crash report: abort | `crash_test abort`: a failed [[assert]]; the report names the caller line in `run` (taken from `[rsp]` for SIGABRT); status 134 |
| **game layer (text, sound)** | text_width / text_center measure correctly | `tests/game_test` prints the widths [[text_center]] and [[text_width]] return: `GAME OVER` at scale 6 must be 318 pixels, the longer line of `ab\nabcd` at scale 1 must be 23 |
| | sound_init and queued lengths | run with SDL's disk audio driver (`SDL_AUDIODRIVER=disk`, `SDL_DISKAUDIOFILE`): [[sound_init]] must return 0 and [[sound_busy]] must report 450 ms after a 100 ms tone, a 200 ms slide and a 150 ms noise |
| | generated audio: 440 Hz tone, falling slide, fading noise | the recorded samples are analysed in Python: the tone's zero crossings must give 420–460 Hz at a peak of exactly 15000 (volume 50), the slide's pitch must be higher at its start than at its end, and the noise's peak must fall to under a third ([[game.inc#Testing sound without speakers]]) |
| | text drawn into a picture | the program's text, drawn through a software renderer, must be saved as a BMP |
| | sound_load converts a WAV (22050 Hz stereo -> 44100 Hz mono) | a 0.5 s stereo 22050 Hz WAV written by Python must load as 22050 samples, and a missing file must give 0 ([[sound_load]]) |
| **heap and collections** | heap/vec/map basics | `tests/collections_test` output equals `tests/collections_test.expected`: block sizes and alignment, reuse of a freed block, big `mremap` growth keeping the data, small → big [[mem_realloc]], [[mem_alloc_zero]], 100000 [[vec_push]]es, [[vec_remove]]/[[vec_pop]], 20000 map updates over 1000 keys, delete, re-set, walk ([[map_next]]) |
| | map matches a Python dict after 200000 random operations | `tests/map_stress_test` runs a xorshift64-driven sequence of [[map_setn]]/[[map_deln]] over 3000 keys; `run.sh` replays the same sequence on a Python `dict` and compares the final contents |
| | mem_free stops on double_free | `tests/runtime_fail/double_free.asm` must die with exit status 134 and the `nasmkit: mem_free` message |
| | mem_free stops on invalid_free | the same for `tests/runtime_fail/invalid_free.asm` (freeing a `.data` address) |
| **files** | read_file / write_file / next_line | `tests/file_test` writes a file, reads it back, splits lines (with and without a final newline), reads a 300 001-byte file and `/proc/self/status` (size 0 in `stat`): [[read_file]], [[write_file]], [[next_line]] |
| | read_file missing file | the error message for a missing file |
| | wc matches wc(1) | `examples/wc` gives the same counts as the system `wc` on three files |
| | wc on stdin (line reader) | the same through a pipe, which uses [[reader_init]] / [[read_line]] |
| | wc across reader buffer refills | a 1.3 MB file (`seq 1 200000`), so lines cross the 64 KiB reader buffer |
| **incremental builds** | unchanged source is skipped | a second `nkbuild` prints `up to date` |
| | edited source rebuilds | after `touch`, it rebuilds |
| | --force rebuilds | `nkbuild -f` always rebuilds |
| | incbin dependency: up to date from any directory | a program that `incbin`s a file, built once, is up to date when nkbuild is started from another directory |
| | changed incbin file rebuilds | touching the `incbin` file makes the next build rebuild |
| | hello | `examples/hello x` reports one argument |
| **projects** | nknew project builds and runs | `nknew project` in a temporary directory, then `nkbuild` on `src/greet.asm` **started from `/`** (another directory); the program must print `Hello, world!` ([[Multi-file Projects]]) |
| | project: up to date | a second build of the directory says `up to date` |
| | project: one changed source reassembles one file | after touching `src/greet.asm`, exactly one `nasm` runs |
| | project: changed header reassembles its users | after touching `include/greet.inc`, both sources are reassembled |
| | --single assembles one file, with the project's include dirs | `nkbuild --single -f src/greet.asm` must run `nasm` exactly once, pass the project's `include/` directory with `-I`, and report no error |
| **regressions** | cstr keeps local label scope | `tests/cstr_scope_test` has a [[cstr]] inside a loop, between `.loop:` and `jnz .loop`; it must assemble and print `tick` three times |
| | ccallf rejects bare label | `tests/should_fail/ccallf_bare_label.asm` must **fail** to build, with the message `must be a literal with a decimal point` ([[ccallf]]) |
| | macros reject narrow arguments | `tests/should_fail/narrow_argument.asm` (`print_udec ax`) must **fail** to build with `is not 64 bits` ([[How Macro Arguments Are Passed#What you may pass]]) |
| | macros reject rsp arguments | `tests/should_fail/rsp_argument.asm` (`print_udec qword [rsp+8]`) must **fail** to build with `uses rsp` |
| | .if rejects unsized memory | `tests/should_fail/unsized_condition.asm` (`.if [x] > 5`) must **fail** with `needs a size` ([[if\|.if]]) |
| | .if requires spaces around operators | `tests/should_fail/condition_spaces.asm` (`.if rax>5`) must **fail** with `put spaces around the operator` |
| | proc rejects an argument named byte | `tests/should_fail/sizeword_argument.asm` (`proc first_byte, byte`) must **fail** with `is an operand size word` ([[proc]]) |
| | nksizecheck flags unsized memory operands | building a file with `mov [x], 5` prints the `memory operand has no size` warning for that line and not for the `mov qword [x], 5` line ([[Building with nkbuild#The size check]]) |
| | term_raw twice then term_restore | calling [[term_raw]] twice, then [[term_restore]] once, leaves the terminal in normal mode (`stty -a` shows `icanon` and `echo`) |
| | fail restores terminal | [[fail]] in raw mode shows the cursor, leaves the alternate screen, restores the mode and exits with 1 |
| | Ctrl+C restores terminal, exits by SIGINT | Ctrl+C in `examples/ansi_demo` restores the terminal and the program dies by `SIGINT` (status 130) |
| | term_raw without a tty is harmless | the same programs with stdin not a terminal run normally |
| **cat** | binary file, stdin, continues after error | `examples/cat` copies 200 KB of random bytes exactly, copies stdin, and on a missing file prints an error, continues with the next file and exits with 1 |
| **sockets** | echo server round trip | starts `examples/echo_server` on a random port, sends `ping`, expects `ping` back |
| **terminal** | ansi raw keys | runs `examples/ansi_demo` in a pseudo-terminal (`script`), types `z` and `q`, checks the coloured key code and `Bye.` |
| | ncurses demo | runs `examples/curses_demo` in a pseudo-terminal, sends Down and `q`, expects a clean exit |
| **graphics** | sdl2 runs (dummy video) | `examples/sdl_demo` with `SDL_VIDEODRIVER=dummy` must still be running after 1 s (no window appears) |
| | gtk callback | `examples/gtk_hello` under gdb: stops at `gtk_main`, calls the `on_click` callback by hand, checks the label text `Clicked 1 time(s)` |
| | paint: events + cairo render | `examples/paint` under gdb: fakes a button press and a motion event, checks that 2 points were recorded, renders `on_draw` into a 100×60 PNG |
| **applications** | apps/todo builds, apps/notes builds, apps/snake builds, apps/breakout builds | `nkbuild apps/todo`, `nkbuild apps/notes`, `nkbuild apps/snake` |
| | todo -a / -l | three items added from the command line, then listed |
| | todo full-screen: move, toggle, add, reorder, delete | a scripted key session in a pseudo-terminal (Down, Space, `a` + text, `KK`, Home, `d`, `q`); the saved file must contain exactly the expected three lines (see [[Application - todo]]) |
| | notes: load, edit (title *), save | `apps/notes` under gdb: loads a file, inserts text, checks the window title shows `*`, calls `doc_save`, checks the new title and the saved file (needs a display; see [[Application - notes]]) |
| | snake rules match an independent model (8 seeds) | `apps/snake/build/snake --test SEED 3000` and `tests/snake_model.py SEED 3000` (a Python re-implementation of the rules, generator and autopilot) must print the same line for 8 seeds (see [[Application - snake]]) |
| | snake draws a frame without a window | `snake --shot FILE 7 400` must write a 768×576 BMP, drawn through a software renderer (no display needed) |
| | snake game loop runs (dummy video) | the windowed game with `SDL_VIDEODRIVER=dummy` and `SDL_AUDIODRIVER=dummy` must still be running after 1 s |
| | breakout physics checked every step (3 x 100000 steps) | `breakout --check SEED 100000` for 3 seeds: after every step the ball is in the field, not inside a standing brick, the score equals the bricks destroyed, the brick count is right ([[Application - breakout#How it is tested]]) |
| | breakout: lives run out, game over | `breakout --idle 1 100000` (the paddle never moves) must end with `lives 0` |
| | breakout draws a frame without a window | `breakout --shot FILE 4 2500` must write an 800×600 BMP |
| | breakout game loop runs (dummy video) | the windowed game with `SDL_VIDEODRIVER=dummy` and `SDL_AUDIODRIVER=dummy` must still be running after 1 s |
| | snake title screen draws, breakout title screen draws | `snake --title-shot FILE` and `breakout --title-shot FILE` must write a picture of the title screen |
| **install** | make install: installed nknew/nkbuild work anywhere | `make install PREFIX=$TMP/prefix`, then the installed `nknew structured` and `nkbuild` build and run a program in another directory ([[Installation and Toolchain#Installing the kit]]) |
| | installed nkbuild uses the installed headers | its `nasm` command line must use `PREFIX/share/nasmkit/include` |
| | make uninstall | removes `PREFIX/bin/nkbuild` again |
| | nkcheck: requirements present | `tools/nkcheck` exits with 0 |
| **course programs** | course: all N programs build and print what they should | every `course/LESSON/NAME.asm` of the [[Course Overview|course]] is built with nkbuild. If `NAME.expected` exists, the program is run in its own folder (input from `NAME.stdin` if present, otherwise none; arguments from `NAME.args`, one line) and its output must equal `NAME.expected` exactly. A full-screen program has `NAME.keys` and `NAME.screen` instead: it is run in a private tmux terminal (80×24), the keys are sent, and the screen must equal `NAME.screen` (see *Full-screen programs* below). A program without either (a window) only has to build. One `PASS` line covers them all; each failure gets its own `FAIL` line with the build error or the first lines of the difference. See `course/README.md` |
| **Lite XL plugin** | plugin: Lua syntax | `luac5.4 -p editor/lite-xl/nasmkit.lua` |
| | plugin: goto-definition, goto-struct, help, outline, autocomplete, breakpoint, build | the Lite XL AppImage is extracted and run headless (`SDL_VIDEODRIVER=dummy`) with the plugin and `tests/lite-xl/plugin_test.lua`, which drives it: F12 on `list_toggle` in `apps/todo/src/ui.asm` must open `list.asm` at `proc list_toggle`; F12 on `Item.done` must reach `struc Item`; F1 on `print` must open `print.md`; the outline must list `ui_run`; autocomplete must offer `print`, `.while`, `imul`, `map_slot`; F8 must log a breakpoint; F7 must build the project. Skipped without `~/bin/LiteXL*.AppImage` ([[Lite XL Workflow#How the plugin is tested]]) |
| | plugin: diagnostics, build on save | in the same run: a build with an error and warnings marks the right lines with the right severity and message, F4 / Shift+F4 visit them, marks follow inserted and deleted lines, a linker error is marked, build on save is debounced, runs in the background and does not jump ([[Lite XL Workflow]]) |
| | plugin: theme, macro-highlighting | in the same run: the energy-green theme is applied (fresh profile) and nasmkit macros (`proc`, `print`, `.if`) are highlighted as `keyword2` ([[Lite XL Workflow#The energy-green theme]]) |
| | plugin: a theme set in init.lua is kept | a second profile whose `init.lua` loads `colors.summer` must keep it |
| | plugin fixes: panels, F12, F7 on an .inc, breakpoints, build hook | every other `tests/lite-xl/NAME_test.lua` runs in a headless Lite XL of its own, one `PASS` line per check (`plugin NAME: CHECK`); the groups below describe them. `tests/lite-xl/fixes_test.lua`: panels stay read-only for every kind of edit and Enter in a panel opens its line; F12 finds data labels without a colon and the local label of the caret's scope; F7 on a project's `.inc` file builds the project (a lone `.inc` is refused); F8 breakpoints move with inserted and deleted lines, go with a deleted line and are saved; the build-finished hook gets the target and the output |
| **ncurses** | ncurses demo; ncurses.inc helpers; crash report and fail readable | `examples/curses_demo` and `tests/curses_test` driven through tmux: the screen after each key, [[mvprint]] with UTF-8 and formats, and that a crash or [[fail]] leaves a readable message on the normal screen |
| **view** | pages, search, end, numbers, resize; wide characters; edge cases | [[Application - view]] driven through tmux, screen checked after each step (with color codes for the highlighting); an empty file, a CRLF file, CJK text, emoji, combining accents, broken bytes, a character cut by the edge; a missing file's message |
| **more syscalls** | syscalls2 | `tests/syscalls2_test` output equals `tests/syscalls2_test.expected` (epoll, waitid, pread/pwrite, readv/writev, mprotect, mincore, getrandom ...) |
| **UTF-8** | char_width, utf8_decode | [[char_width]] of all 1,114,112 code points against Python's Unicode data; [[utf8_decode]] on random byte soup with every kind of broken sequence, against a model |
| **static linking** | libc, ncurses, relink, SDL2 refused | `nkbuild --static` ([[Building with nkbuild#Static linking: programs to give away]]) |
| **audit** | ABI, heap, regressions, crash with garbage rbp, size and range checks, paths with spaces, nkaddr | `tests/audit/abi_test`: 109 library calls must keep rbx, rbp, r12–r15, rsp and the direction flag; `heap_stress`: 200,000 random allocate/resize/free operations with every block's contents verified; big blocks: double free after 20,000 other blocks, use after free and overrun must crash at once, the mapping count stays small, and the heap still works under `ulimit -v`; small blocks: a double free after 1000 same-size allocations and a write after free must be reported; with `NK_HEAP_DEBUG=1` a write after free and an overrun crash at their line, and the stress test and the regression checks still pass; one check per bug found in the December 2026 audit |
| **random inputs and the docs programs** | argument placement, strings and parsers, read_line, doc programs | `tests/audit/run.sh`, in parallel: random programs that pass arguments in random registers and memory to `ccall`, the syscall loader and `print`; 1250 random `parse_*`/`str_*`/`next_token` cases against Python; [[read_line]] against a model on long and odd lines, from files and through pipes in random chunks; every complete program in this vault built (one marked `<!-- doccheck: fails -->` must fail, one marked `<!-- doccheck: skip REASON -->` is left out) |
| **nkgdb** | nk-regs, nk-str, nk-mem, nk-stack, nk-heap, nk-vec, nk-map, nk-macro, nk-next, nk-why | `tests/checks/nkgdb.sh` drives [[nkgdb]] in batch mode on `tests/nkgdb/inspect.asm` and `crash.asm`: registers, strings, dumps, heap blocks (live, held, written after free, on a free list, freed big block), heap statistics, Vec and Map, macro listing and stepping, and `nk-why` on 10 kinds of crash; skipped without gdb |
| **Debian package** | make deb | the package is built, unpacked and used to build and run a program; no group- or world-writable files |
| **simd** | cpu_has, cpu_require, SSE2 string routines | `tests/checks/simd.sh`: [[cpu_has]] against `/proc/cpuinfo` for 30 features; the [[cpu_require]] message and exit status; the SSE2 [[strlen]], [[str_chr]] and [[mem_eq]] against Python on 2 × 4805 cases, including strings that end right before an inaccessible page, and that xmm, rcx and rdx are kept |
| **networking** | ip_parse, resolve, TCP, httpd, http_get | [[ip_parse]]/[[ip_format]] against Python's `ipaddress` on 3030 strings; [[resolve]] against a hosts file with comments, aliases, IPv6 lines and duplicates, every name in the real `/etc/hosts`, and `tests/fake_dns.py` on 127.0.0.1 (A, CNAME then A, NXDOMAIN, no data, SERVFAIL, a wrong-id reply ignored, a dropped first query, a cut-off reply, silence, nobody listening); a client and server in one program (read_line on a socket, 4 MiB checksum, receive timeout, EPIPE without a signal, refused and timed-out connects); [[Application - httpd]] driven by `tests/httpd_check.py` and `tests/checks/net.sh` in 42 checks (headers, 404/301/400/414/501/505, 13 path traversal attempts, symlinks in and out, a 5 MiB file byte for byte, listings of 5000 entries and of 1.1 MB in full, 200 requests, keep-alive and pipelining, slow, stalled and dribbling clients, the log; the -c configuration file: values used, command line wins, unknown-key warnings, 8 bad values); [[Example - http_get]] against that server. No internet needed |
| **directories (dir.inc, ff)** | glob_match, paths, dir_next, dir_walk, ff | [[glob_match]] against the C library's `fnmatch` on 30000 random patterns and Python's on 15000; [[path_join]], [[path_base]], [[path_dir]], [[path_ext]] against `os.path` on 4008 paths; [[dir_next]], [[dir_walk]], [[file_type]], [[file_size]], [[is_dir]] against `os.listdir`/`os.lstat` models (an unreadable directory, a link loop, 3000 entries, paths past `PATH_MAX`, 600 levels, `WALK_SKIP`/`WALK_STOP`); [[Application - ff]] against `find` for every option and combinations |
| **running programs (spawn.inc)** | statuses, signals, PATH, capture sizes, 1 MiB both ways, timeouts, no fd leaks or zombies | `tests/spawn_test` must print `tests/spawn_test.expected`: exit statuses and 128+signal, `-ENOENT`/`-EACCES`/`-EINVAL`, `PATH` search (non-executable candidates skipped, no `#!`, empty entry, default `PATH`), [[spawn_env]], capture at, over and at zero buffer size, [[run_capture_alloc]] of 1 MiB, 1 MiB through `cat` both ways, input not read, `SIGPIPE` restored, the child's signal mask, [[run_timeout]], [[wait_pid]]/[[wait_any]] with limits, [[kill_pid]], [[pipe_run]] statuses, the open files of children and parent, no zombies |
| | environment without args_init; closed stdin/stdout; libc main | `spawn_test noenv`, `lift`, `lift0`; `tests/spawn_main_test` with and without [[args_init_main]] |
| | cmd_split matches Python shlex.split | about 3000 hand-picked and random command lines split by [[cmd_split]] and `shlex.split` must agree, errors included |
| | spawn routines keep rbx rbp r12-r15 rsp and DF | `spawn_test abi`: 24 calls with sentinel registers |
| | par (5 checks) | [[Example - par]]: 50 jobs all output, never more than `-j 3` at once, each job's output in one piece, jobs read `/dev/null`, failures, signals and `-t` timeouts reported, exit status 1 |
| **hash (hash.inc, sha256sum)** | xxh64, sha256 (plain and SHA-NI), file routines, ABI, sha256sum | `tests/xxh64_ref.py` against 11 published XXH64 values; [[sha256]] on 2518 messages (random lengths, block edges, 1 MiB, the NIST vectors) against `hashlib`, with the plain routine and with SHA-NI, and [[xxh64]] on 2572 messages with random seeds against the Python reference, each one shot and streamed in random pieces; [[xxh64_file]]/[[sha256_file]] on files of 0 B–10 MiB with limits, `-ENOENT`, `-EISDIR`; 43 calls keep the callee-saved registers; [[Example - sha256sum]] against coreutils `sha256sum` |
| **vec_sort** | sorted, stable, nothing lost | [[vec_sort]] on 8-byte numbers and 24-byte records with many equal keys, up to 20000 items: sorted, equal keys in their original order, the sum of the numbers unchanged |
| **dupes** | model on 30 random trees, the report, overlapping folders, errors | [[Application - dupes]]: `tests/dupes/model.py` builds random trees with traps (equal sizes that differ in the last byte, equal first 4 KiB, hard and symbolic links, empty and hidden files, an unreadable file, odd names, random options) and compares `dupes -p` with groups computed from the bytes in Python, then runs `-D` and `-L` with random keep rules on 20 trees each (the right file kept with all its names, every name of the other copies gone or linked, nothing else changed); `tests/dupes/race.py` changes files while `-D` waits for `yes` (they must be left alone); `tests/dupes/ui_check.sh` drives the `-i` chooser through tmux; a fixed tree checks the human report word for word, a folder named twice, `-z`, no duplicates, an unreadable folder (exit 1) and bad options (exit 2) |
| **benchmark programs** | bench --check | `bench/run.py --check`: builds the assembly, C++ and Python versions of the benchmark and checks that all of them give the same answer on a small data set ([[Benchmark - Assembly, C++ and Python]]); skipped without g++ or the OpenSSL headers |
| **memory search** | mem_find/_nocase/chr/rchr/count, SSE2 code | `tests/memfind_test`: 100,000 random cases each against byte loops, on the AVX2 and the SSE2 code, every buffer ending right before a page that cannot be read; 16,000 newlines for the counter overflow guard ([[mem_find]]) |
| **seek** | seek = grep, all threads, options, errors, colors | [[Application - seek]]: `tests/seek_corpus.py` builds a tree with edge cases; `seek -j 1` must print exactly what GNU grep `-rF` prints, in the same order (56 cases); all threads: the same lines, each file in one piece; hidden files, `-g`, links, binary files, stdin, exit statuses, unreadable files, colors through `script` |
| **nklint** | cases, the kit is clean, nkbuild runs it | `tests/nklint_cases.py`: 24 small programs [[nklint]] must flag (or leave alone) exactly; every program in the kit must be clean (except lesson 3's deliberate trap, which must be flagged at its line by `nkbuild`); `NK_NO_LINT=1` turns it off |
| **unit tests (test.inc)** | runner output, crash, timeout, filters, registers kept, nk test | `tests/testinc/calc_test` (a program %included into its tests) must print exactly `calc_test.expected`: passing and failing checks of every kind with their lines and values, a crash (with its crash report) and an endless loop that fail only their test, the summary and exit status; name filters; `NK_TEST_NOFORK`; `regs_test`: a passing and a failing check keep all general registers, the flags and `xmm0`–`xmm15`; `nk test` on a file, a folder and a new project (also `make test`); a C-library program (`money.asm`: `main`, `printf`, `snprintf`) tested the same way, its `printf` output before the PASS line also into a pipe ([[test.inc]]) |
| **nk** | new, run, args, project, doc, watch | [[nk]] `new` + `run` in an empty folder, arguments after `--`, several programs (asks which), inside a project's `src/`; `nk doc` renders notes (front matter gone, links as words), unknown names, `-s` search; `nk watch` builds and runs again after the source changes |
| **command-line options (opts.inc)** | help, version, every message, forms and modes, random argument vectors, table errors, seek and ff options | `tests/checks/opts.sh`: `tests/opts_test` (every option kind) prints exactly `tests/opts_test.help` (and `.help-long` for `OPTS_LONG_ONLY`); 21 mistakes give their exact message, the usage line and exit 2; `tests/opts_model.py` compares stdout, stderr and status with a Python model on 4000 random argument vectors in every mode (and must catch a deliberately wrong model); a short name twice and an option outside a table fail to assemble; seek with options after TEXT and long names; ff's help and operand order |
| **command-line options: commands, optional values, negative numbers** | the help of every table, every new message, the forms, random argument vectors, table errors | `tests/checks/optsx.sh`: `tests/optsx_test` (a top table with three commands, one nested) prints exactly the sections of `tests/optsx_test.help` for all 6 tables in both kinds of mode; 32 mistakes (`missing command`, `unknown command`, signed ranges, optional values) give their exact message, the usage line of the table in use and exit 2; `tests/opts_model.py --commands` compares with the Python model on 3000 random argument vectors in every mode and must catch three deliberately wrong models; 9 misuses of `opt_optional`, `opts_command` and signed ranges fail to assemble; `opt_size` takes `1m`, `2g`, `1t` |
| **buf (buf.inc)** | random operations, buf_print, big writes, ABI, misuse | `tests/checks/buf.sh`: 12 random scripts of 3000 operations (every macro, self-append, clear/free/flush) run by `tests/buf_test` must give exactly the bytes of the Python model `tests/buf_model.py`; [[buf_print]] must equal [[sprint]] on 600 random formats; 40 MiB written with one [[buf_write]] into a slowly read pipe while a timer signal interrupts the write must arrive intact; 19 calls keep the callee-saved registers; [[buf_commit]] past the reserve and running out of memory stop the program with their messages |
| **ini (ini.inc)** | random files against a model, ABI, a hand-made file | `tests/checks/ini.sh`: 1500 random INI files (tricky whitespace, comments, quotes, CRLF, BOM, no final newline, empty values, duplicate keys and sections, one bad line in about a third) read with [[ini_load]] and [[ini_parse]] must give the same keys, order, error line numbers and [[ini_get]]/[[ini_get_num]]/[[ini_get_bool]] answers as `tests/ini_model.py`; 16 calls keep the callee-saved registers |
| **clearer build errors** | argument counts, misspelled names, missing include, `.if` with `=` | `tests/checks/nkerrors.sh`: small programs with one mistake each must fail to build with nkerrors' message at the right line (`takes 2 arguments, not 1` with the syntax, `did you mean`, `is %include ... missing?`, the undefined-symbol hint, `use == to compare`); a macro called without arguments must fail instead of becoming a label; correct code builds as before ([[Building with nkbuild#Clearer messages]]) |
| **regex (regex.inc)** | Python re model, errors, linear time, threads, grep, ABI | `tests/regex_model.py`: 173 fixed cases (every syntax element, empty matches, anchors, loops around empty matches, `$` before a final newline, 41 bad patterns with message and offset) and 2500 random patterns on 10000 short texts plus 500 on texts of 100–3000 bytes against Python's `re`, loops around empty matches included (a case Python does not finish in 0.2 s is checked for linear time and self-consistency instead) (span, all groups, `fullmatch`, first matching line); `(a*)*b`, `(a\|a)*b`, `(a?){30}a{30}` ... on 50 KB in linear time; 8 threads sharing one handle; [[regex_find_line]] with the DFA and with the VM alone against `grep -cE` on the kit's sources and on patterns that overflow the DFA; 20 calls keep the callee-saved registers |
| **Lite XL: tests and output** | F6, Shift+F6, Shift+F5, run on save (through the build hook, not the wording of a log message) | `tests/lite-xl/run_test.lua`: F6/Shift+F6 tests (marks with values, crash, one test, a test file that does not build), Shift+F5 output panel (exit status, signal, arguments, stdin, the time limit stopping a loop), run on save; plus `toolbox_test.lua` for the plugin's toolbox (run_capture, panels) |
| **nklist and the machine-code column** | bytes and offsets against the object file, the editor column and expansion panel | `tests/checks/nklist.sh` (`tests/nklist_check.py`): [[nklist]] against the object file and `objdump -d` on 5 programs (3414 instructions), a broken copy caught, table/-e/--text/--tsv/error output; `tests/lite-xl/listing_test.lua`: column values, drawing, staleness after edits, save/undo, the proc size in the status bar, the expansion panel (print, invoke, .if, proc, a plain line, unsaved text), the seek and httpd sources |
| **Lite XL: debugger** | breakpoints, stepping, registers, crash, stop | `tests/lite-xl/debug_test.lua`: a breakpoint hit (line, register value, panel), arguments, step over a print line (one step), step into an invoke, change marks, an F8 breakpoint added during a session, run to the caret, continue to the exit (exit code shown), a crash (line, nk-why, xmm decoded), stop (no gdb or program left), the missing-gdb message |
| **nkfmt and Lite XL formatting and snippets** | identical objects, idempotent, the editor commands | `tests/checks/nkfmt.sh` (`tests/nkfmt_objects.py`): every .asm/.inc of the kit, formatted, assembles to identical objects and formatting twice changes nothing; an exact messy-file example; --check, -i, stdin, off/on regions, column options, errors. `tests/lite-xl/edit_test.lua`: Ctrl+Alt+A on a whole file and a selection (exact text, one undo, caret line); snippets: tab stops, Shift+Tab, Esc, a macro snippet, Tab still indents and completes, a user snippets file, Ctrl+Alt+S |
| **nklint --state and Lite XL symbols** | register state, hover, references, rename, search | `tests/checks/nklint_state.sh` (`tests/nklint_state_cases.py`): 18 cases of what nklint knows about a register at a line. `tests/lite-xl/symbols_test.lua`: every kind of hover (and the box drawn and hidden), references on a copy of apps/todo (local labels, arguments, struct fields), rename through the F2 prompt with undo (the project still builds, `nm` shows the new name, strings and comments untouched, refused names), project search (plain, `-i`, `re:`, the jump selecting the match) |
| **nklint sizes** | struct fields and data labels | `tests/nklint_sizes_cases.py`: 23 small programs: 8 bytes written into a 1-byte field, partial writes and reads, size words that say a partial read is meant, macro arguments, `dd` read as a qword, buffers, offsets inside fields, indexed arrays, SIMD loads, a kit struct from an include, a struct inside a struct, `movsd`, `pop`, `lea`, `; nklint: ok`, `--no-sizes` ; `tests/nklint_types_cases.py`: 17 cases of a field of another struct through a register (mem_alloc, vec_at, lea of a struct array, `X_size` steps, `; reg: T*` comments, typed proc arguments, pointer fields, nested structs, branches that agree or not, labels) |
| **Lite XL: live lint** | typing in .asm/.inc | `tests/lite-xl/live_test.lua`: a clobbered register typed into an unsaved buffer is marked at its line within 2 s, one run per burst of typing, the fix removes it, another file's build error stays, a superseded run never shows, a build takes over its nklint warnings, toggle off clears; every nklint case also runs through `nklint --stdin` |
| **course lesson 15** | nklint and nk test on the lesson's program | the warnings and the test failures that lesson 15 quotes for `course/15-everyday/first_try.asm` are exactly what nklint and `nk test` print (paths stripped), and the fixed `reading.asm` passes its tests (`tests/checks/course15.sh`) |
| **nkdu** | model on 40 random trees, -x, errors, the screen through tmux | [[Application - nkdu]]: `tests/nkdu/model.py` builds random trees (sparse files, hard links inside and across directories, symbolic links, hidden and odd names, sometimes an unreadable directory) and compares `nkdu -o -` (random `-a`, `--apparent-size`, `-s`, `-e`, `-j`) with sizes computed by Python from `os.lstat` (report, error lines, exit status); `-x` against Python on `/dev`; the browser in tmux: order, open, up, sort, graph styles, delete refused with n and done with y (the files gone, the total equal to a new report), 40x10 and a resize, an unreadable directory and a delete that fails half-way |
| **ncurses cutting** | curses_addn/_dots/_tail and curses_addspan against a model; pad and fill | `tests/curses_test` through tmux at 80 and 40 columns, compared with `tests/curses/model.py` (CJK, an emoji, a combining accent and broken bytes cut at 0..10 columns, every scroll offset, the `…`, colors, fill after text at the right edge and in the bottom right corner); the model must reject a wrong screen |
| **small helpers** | Stat, stat_type, struc-sized locals, errno_str, is_tty, fmt_size, thread.inc in main | struc Stat against C's offsetof/sizeof; stat_type on every file type; struc-sized locals (forward references) laid out like numeric ones; errno_str; is_tty with and without a terminal; fmt_size/buf_size against Python on 10,000 sizes; thread.inc in a libc main program (`tests/checks/small.sh`) |
| **tree walks** | the walk entry, WALK_POST, remove_tree | `tests/checks/walktree.sh`: the walk entry (parent data, name + dirfd, data in error and after calls) and `WALK_POST` against a Python model on 40 random trees, `dir_walk` and `dir_walk_parallel` on 1/4/all threads; `remove_tree` against an rm model (000/555 directories, links out of the tree untouched); limits; refusal of `/` and `REMOVE_XDEV` in a user namespace (skipped without one) |
| **threads (thread.inc)** | threads, parallel_for, the heap and print from threads, crashes in threads, the work queue | `tests/checks/thread.sh`: 8 and 300 threads started and joined with their results; atomic, mutex and compare-and-swap counts exact; the heap (also with `NK_HEAP_DEBUG=1`) and [[vec_sort]] from 8 threads at once; [[parallel_for]] runs every index exactly once (0 to 100000 items, 1 to more threads than items); [[print]] from 8 threads mixes no lines; a stack overflow and a crash in a thread are reported at their line; callee-saved registers kept; [[queue_push]]/[[queue_pop]] with one producer and 6 waiting consumers (300000 items each taken once), and items that push items end when all work is done |
| **documentation** | docs | `tools/doccheck`: every public macro has a note in this vault, every `[[link]]` resolves, every macro note has the required sections, the [[Macro Index]] is current |

The two GTK checks need a display (`DISPLAY` or `WAYLAND_DISPLAY`) and gdb. Without them they print `SKIP ... (no display)`. They do not open a visible window for long: the program is stopped at `gtk_main` before the main loop draws anything, then killed.

## Optional libraries and skipped checks

ncurses, GTK 3 and SDL2 are optional ([[Installation and Toolchain#What each tool does]]). A program that `%include`s [[ncurses.inc]], [[gtk.inc]] or [[sdl2.inc]]/`game.inc` needs that library's development files, which `pkg-config` finds as `ncursesw`, `gtk+-3.0` and `sdl2`. When one is missing:

- `make` builds everything else and prints one line for each example it leaves out, for example `skipping examples/gtk_hello: no gtk+-3.0`. `make apps` (and so `make install` and `make deb`) leaves out `view` (nkview) without ncurses.
- `make test` skips the checks of those programs with the same reason instead of failing: `SKIP  game_test (and its checks) (no sdl2)`, `SKIP  template gtk builds (no gtk+-3.0)`, `SKIP  apps/notes (builds and its checks) (no gtk+-3.0)`, one line for the course lessons left out (`SKIP  course: 12 programs (no sdl2 ncursesw)`), the ABI check (its test program uses `game.inc`, so it needs SDL2), and the docs programs that use those layers (counted in the docs line: `..., 4 skipped (no gtk+-3.0)`).

The run still ends with `0 failed`. Install `libncurses-dev`, `libgtk-3-dev` and `libsdl2-dev` to run every check.

Other checks skip for their own reasons, always with the reason in brackets: the Lite XL plugin tests without `~/bin/LiteXL*.AppImage` or without `luac5.4` (Debian package `lua5.4`), the full-screen checks without tmux, the debugger checks without gdb, the Debian package without `dpkg-deb` and `fakeroot`.

## On GitHub

Every push runs `make test` on GitHub Actions (`.github/workflows/test.yml`): a Debian sid container with all the libraries above, run as a normal user so the permission checks mean what they say. The workflow also downloads the official Lite XL AppImage (`LiteXL-v2.1.8-addons-x86_64.AppImage`, a fixed version whose SHA-256 checksum is checked) into the user's `~/bin` and installs `lua5.4`, so the editor plugin tests run there too, headless like on your machine. Only the GTK checks that need a display skip.

## Running parts by hand

The test programs stay in `tests/build/` and the examples in `examples/build/` after a run, so you can rerun one check:

```sh
tests/build/fmt_test | diff - tests/fmt_test.expected
examples/build/wc README.md
tools/doccheck -v
```

`tools/doccheck -v` also prints a summary line on success: notes, macros and links checked.

## Full-screen programs

`tests/tmux_screen.sh KEYS PROGRAM [ARGS]` runs a program in a detached tmux on its own socket (your own tmux sessions are not touched), 80×24, sends keys and prints the screen:

```text
$ cat menu.keys
keys: Down Down
snap
keys: Up
keys: Enter
$ tests/tmux_screen.sh menu.keys build/menu
  Choose with the arrows, Enter to pick:
...
----
you chose: Load game
[exit 0]
```

Lines of a keys file: `keys:` (tmux key names: `Down`, `Enter`, `q`, `C-c`), `text:` (typed as is), `wait: SECONDS`, `snap` (print the screen now), `attr` (the same, with color codes), `resize: 60x10`. The last screen is always printed, then `[exit N]`. Save its output as the expected `.screen`, and the course harness, or your own test, compares against it.

## Adding a test

Most tests are a small program whose output is compared with a file.

The course works the same way with no edit to `run.sh` at all: a new `course/LESSON/NAME.asm` with a `NAME.expected` (and, if needed, `NAME.stdin` / `NAME.args`), or for a full-screen program a `NAME.keys` and the expected `NAME.screen` (see [[#Full-screen programs]]), is picked up by the **course programs** group (see `course/README.md`).

1. Write `tests/NAME_test.asm`. Print results with [[print_udec]], [[print_hex]], [[print_lit]] and friends, one result per line. The build step builds every `tests/*_test.asm` automatically, so a test that does not assemble already fails `make + nkbuild`.
2. Run it and check the output by hand. When it is right, save it:
   ```sh
   tools/nkbuild tests/NAME_test.asm
   tests/build/NAME_test > tests/NAME_test.expected
   ```
3. Add a check to `tests/run.sh`, in the group it belongs to, or, for a group of its own, write a new file `tests/checks/GROUP.sh` (every file there is sourced by `run.sh` after the main groups; start it with `echo "== group name"`; see `tests/checks/README.md`). Use the helpers `ok`, `bad`, `skp` (skipped, with a reason) and `check`:
   ```sh
   out=$(tests/build/NAME_test 2>&1)
   [[ "$out" == "$(cat tests/NAME_test.expected)" ]] && ok "NAME" || bad "NAME" "$out"
   ```
   `check NAME COMMAND...` passes when the command exits with 0, which suits tests that are a pipeline or a `cmp`:
   ```sh
   check "cat binary file" cmp <($B/cat "$TMP/big") "$TMP/big"
   ```
   `$TMP` is a temporary directory removed at the end; `$B` is `examples/build`.
4. A test that must **not** assemble goes in `tests/should_fail/` (it is not built by the build step); check its error message in `run.sh` the way the `ccallf rejects bare label` check does.
5. A program that needs `main` or a C library is fine: the `; nk-libs:` and `%include` rules of [[Building with nkbuild]] apply to tests too.

If you add a macro to `include/`, the documentation check fails until the macro has a note: see [[Recipe - Add a New Macro]] and [[Writing the Docs]].

## See also
- [[Building with nkbuild]]
- [[Installation and Toolchain]]
- [[Writing the Docs]]
