---
tags: [getting-started, editor]
---
# Lite XL Workflow

The nasmkit plugin for Lite XL (`editor/lite-xl/nasmkit.lua`) builds, runs and debugs the `.asm` file you are editing with one key, jumps to the first error, marks every error and warning in the code, can build each time you save, opens the documentation for the word under the cursor, finds definitions, lists a file's procs, completes macro and instruction names, keeps breakpoints for gdb, and highlights `.inc` files as assembly. This note describes everything the plugin does. Installation is in [[Installation and Toolchain#Lite XL]].

## Keys and commands

| Key | Command | What it does |
|---|---|---|
| F7 | `nasmkit:build` | save, then build the current file with nkbuild ([[Building with nkbuild]]) |
| F5 | `nasmkit:run` | build, then run the program in a terminal |
| F9 | `nasmkit:debug-edb` | build, then open the program in edb |
| Shift+F9 | `nasmkit:debug-gdb` | build, then run [[nkgdb]] (gdb with the nasmkit commands) on it in a terminal |
| Shift+F7 | `nasmkit:show-log` | open the full output of the last build |
| Ctrl+Alt+N | `nasmkit:new-program` | new program or project from a template (see [[Starting a Program with nknew]]) |
| F1 | `nasmkit:help` | open the docs note for the macro or instruction under the cursor |
| F12 | `nasmkit:goto-definition` | jump to where the label, proc, macro, constant or struc under the cursor is defined |
| Ctrl+Alt+O | `nasmkit:outline` | list this file's procs, labels, macros and strucs; pick one to jump there |
| F8 | `nasmkit:toggle-breakpoint` | set or remove a breakpoint on the current line (for Shift+F9) |
| F4 | `nasmkit:next-diagnostic` | go to the next error or warning of the last build ([[#Diagnostics]]) |
| Shift+F4 | `nasmkit:previous-diagnostic` | go to the previous one |
| F6 | `nasmkit:run-tests` | run the tests of the file/project (nk test) in a panel; failed checks marked at their lines with the values ([[Lite XL - Tests and Output]]) |
| Shift+F6 | `nasmkit:run-test-at-caret` | run only the testcase the caret is in |
| Shift+F5 | `nasmkit:run-in-panel` | build, then run with the output in a panel (exit status, time limit, stdin /dev/null; args via `nasmkit:set-run-arguments`) |
| Ctrl+Shift+F5 | `nasmkit:toggle-run-on-save` | run the program into the panel after each successful build on save (like `nk watch`) |
| Ctrl+Alt+M | `nasmkit:toggle-machine-code` | a column right of the code with each line's offset and bytes, a macro line's total size; the status bar gives the size of the proc at the caret ([[Lite XL - Machine Code and Macros]]) |
| Ctrl+Alt+E | `nasmkit:expand-macro` | a panel with every instruction the caret's line becomes (nested macros flattened), with offsets and bytes |
| Ctrl+Shift+F9 | `nasmkit:debug-start` / `-pause` | build and debug in the editor (run to the F8 breakpoints, current line marked, registers and call stack panel); while the program runs: pause it ([[Lite XL - Debugging in the Editor]]) |
| F10 / Shift+F10 | `nasmkit:debug-step-over` / `-step-into` | during a session: one source line (a macro line is one step) / into a call or invoke |
| F5 / Shift+F5 / Ctrl+Shift+F10 | `nasmkit:debug-continue` / `-stop` / `-run-to-caret` | during a session: run on / kill the program and gdb / run to the caret line (outside a session F5 and Shift+F5 run the program) |
| (palette) | `nasmkit:debug-memory`, `-memory-qwords`, `-breakpoint-condition`, `-step-out` | memory at an address (bytes or qwords); a condition for the caret line's breakpoint; run to the caller |
| Ctrl+Alt+A | `nasmkit:format` | line up the selection or the whole file with [[nkfmt]] (one undo step) ([[Lite XL - Formatting and Snippets]]) |
| Tab | `nasmkit:expand-snippet` | after `proc`, `.if`, `testcase`, any macro name ...: expand it; Tab/Shift+Tab walk its blanks, Esc leaves |
| Ctrl+Alt+S | `nasmkit:insert-snippet` | list every snippet (built-in, macros, your `nasmkit_snippets.lua`) and insert one |
| | `nasmkit:edit-snippets` | open your own snippets file |
| (mouse) | | rest the mouse on a word: number in dec/hex/bin/char, Struct.field offset and size, what nklint knows about a register here, where a label/proc is defined, a macro's syntax ([[Lite XL - Symbols and Search]]) |
| Shift+F12 | `nasmkit:find-references` | every use of the name at the caret in the project, in a panel (definition marked) |
| F2 | `nasmkit:rename-symbol` | rename the name at the caret in the program (the nkproject, or the file and what it includes; whole words, not in strings/comments; one Ctrl+Z per open file) |
| Ctrl+Alt+G | `nasmkit:search-project` | search the project with seek (`-i`, `re:`); results by file in a panel |
| | `nasmkit:toggle-live-lint` | nklint marks while you type (registers and sizes), on by default ([[Lite XL - Live Lint]]) |
| | `nasmkit:clear-diagnostics` | remove all error and warning marks |
| | `nasmkit:toggle-build-on-save` | switch [[#Build on save]] on or off until Lite XL restarts |
| | `nasmkit:clear-breakpoints` | remove all breakpoints |
| | `nasmkit:copy-breakpoint-addresses` | build, then copy the code addresses of the F8 breakpoints to the clipboard (what F9 does before it starts edb) |
| | `nasmkit:reload-docs` | read the docs vault again (after you add or rename notes) |
| Enter (in a panel) | `nasmkit:panel-open-line` | in a panel of the plugin (tests, references, search, expansion, call stack ...): go to the place the line names, like a double-click |

The commands are also in the command palette (Ctrl+Shift+P): type `nasmkit`.

Ctrl+Shift+O is Lite XL's own "open project folder", so the outline is on Ctrl+Alt+O.

Build, run and debug work on the **active document**, which must be a saved file ending in `.asm`, or a `.inc` file of a [[Multi-file Projects|project]] (that builds the project). Otherwise the status bar says `nasmkit: current view is not a saved file`, `nasmkit: notes.txt is not a .asm file` or `nasmkit: util.inc is an include file outside a project: build the .asm that includes it`.

## Building (F7)

1. Every modified document that has a file name is saved, not only the current one. An edited `.inc` file is saved too, so the build sees it.
2. `nkbuild FILE.asm` runs in the background, in the file's directory. The editor stays usable. Pressing F7 again while it runs shows `nasmkit: a build is already running`.
3. All output (stdout and stderr together) is written to the build log.
4. On success the status bar shows `nasmkit: built /path/to/build/prog`, followed by `(2 warnings: F4 goes to them)` when there were warnings.
5. On failure it shows the first line that contains `error:` or `fatal:` (or, for a link failure, `undefined reference`), then `(Shift+F7 for full log)`, and the cursor jumps to that error.
6. Either way every error and warning is marked in the code ([[#Diagnostics]]).

### Jumping to the error

The cursor goes to the first **error** of the output: a line of the form `FILE:LINE: error:` or `FILE:LINE: fatal:`, which is how NASM reports errors (`fatal:` is what [[proc.inc]]'s checks print: `fatal: .endif without a matching .if`), or a linker error such as `` FILE:LINE:(.text+0x6): undefined reference to `nowhere' `` (ld finds the line in the debug information). The plugin opens that file (if it is not the current one) and moves the cursor to the line. An error inside an include file therefore opens the include file.

Warnings are not jumped to, since the build succeeded, but they are marked like the errors and F4 visits them. Some NASM warnings matter, for example `signed dword exceeds bounds` (see [[Troubleshooting#signed dword exceeds bounds]]).

## Diagnostics

After every build (F7, F5, F9, Shift+F9, and [[#Build on save]]) the plugin reads the whole output and marks each error and warning in the code:

- a **wavy underline** under the line's code and a **bar at the left edge of the line numbers**: red for an error, yellow for a warning (the theme's error and warning colours). A line with both gets the error colour.
- the warnings of [[nklint]] (a register read after a macro changed it) are marked too.
- with the **caret on a marked line**, the status bar shows the message, for example `` error: instruction expected, found `movv rax' ``. Several messages on one line are joined with `|`.
- **hovering the line number** of a marked line shows the message in the status bar too.

The marks belong to the file, so a file you open after the build shows its marks as well.

What is recognised:

| Output line | Comes from | Mark |
|---|---|---|
| `prog.asm:12: error: ...` | NASM | error |
| `prog.asm:12: fatal: ...` | NASM, nasmkit's macro checks | error |
| `prog.asm:12: warning: ... [-w+...]` | NASM | warning |
| `prog.asm:7: warning: memory operand has no size ... [nkbuild]` | nkbuild's size check (`tools/nksizecheck`) | warning |
| `prog.asm:8: warning: rax is read here, but ... changed it ... [nklint]` | [[nklint]], which nkbuild runs before nasm | warning |
| `` prog.asm:6:(.text+0x6): undefined reference to `x' `` | ld (also when gcc links) | error |

Lines without a line number (`collect2: error: ld returned 1 exit status`) are not marked; the status bar and the log (Shift+F7) have them. NASM's `` ... from macro `foo' defined here `` lines only point at the macro and are skipped: the error is marked on the line that used the macro.

### Moving between them (F4, Shift+F4)

F4 goes to the next marked line after the caret, Shift+F4 to the previous one, in file order and then line order; at the end they wrap around. Both open the file if needed and show the message in the status bar. With no marks the status bar says `nasmkit: no diagnostics`.

### When marks go away

- The **next build replaces them**. One exception: nkbuild reassembles only changed files, so a source that was not assembled again prints no warnings; its old warnings are still true and are kept. Errors never need this: a file with an error has no object file and is always assembled again.
- `nasmkit:clear-diagnostics` removes them all.
- While you **edit**, the marks move with their lines: inserting or deleting lines above a mark moves it, and a mark on a line you delete goes away. Editing the marked line itself keeps the mark (the plugin cannot know whether you fixed it) until the next build. This is the reason the plugin does not simply clear all marks on the first keypress: with marks that follow the lines you can fix several errors one after the other with F4 before building again.

## Build on save

With

```lua
config.plugins.nasmkit = { build_on_save = true }
```

in `init.lua` (or the command `nasmkit:toggle-build-on-save` for the current session), saving (Ctrl+S) a `.asm` or `.inc` file builds it in the background:

- a `.asm` file on its own is built like F7 builds it; a `.asm` or `.inc` file inside a [[Multi-file Projects|project]] builds the whole project. A `.inc` file that belongs to no project builds nothing (there is no program to build), and neither do nasmkit's own `lib/` and `include/` files (use `make` for those).
- no terminal opens, nothing runs, and the cursor does not jump; the marks ([[#Diagnostics]]) and a short status message show the result: `nasmkit: built prog.asm`, `nasmkit: built prog.asm  (1 warning: F4)` or `nasmkit: build of prog.asm failed  (2 errors: F4 goes to them)`.
- saves that come quickly after each other (Save All, or Ctrl+S pressed twice) start one build, 0.3 seconds after the last one (`config.plugins.nasmkit.build_on_save_delay`). A save during a build starts one more build when it ends, so the marks always end up matching the saved files.
- F7 and friends wait for a running background build and then build as usual. The saves F7 itself makes do not start background builds.

The build log (Shift+F7) always holds the output of the last build, background or not.

### The build log (Shift+F7)

The full output of the last build is kept in `~/.config/lite-xl/nasmkit_last_build.log` and Shift+F7 opens it as a document. It contains the `nasm` and `ld`/`gcc` command lines, every warning and error, and the `built:` line. If no build has run yet, the status bar says `nasmkit: no build log yet`.

### Projects

F7 hands the current file to nkbuild, and nkbuild looks for an `nkproject` file in the file's directory and the directories above it. In a [[Multi-file Projects|project]], F7 on **any** file builds the whole project (only the changed sources are reassembled), F5 runs `build/NAME` of the project, and F9/Shift+F9 debug it. Errors in any project file move the cursor to that file. The `project` template of Ctrl+Alt+N creates a project directory and opens its `src/main.asm`.

## Running (F5)

F5 builds first. If the build succeeds it opens a terminal that runs the program in the source file's directory, then prints the exit status and waits:

```text
Hello, assembly!
6 * 7 = 42

[exit code 0] press Enter to close
```

The exit code is the value given to [[sys_exit]] or returned from `main`. A crash shows as 139 (128 + signal 11, `SIGSEGV`); see [[Debugging with edb and gdb#Catching a segfault]].

F5 gives the program no command-line arguments. `config.plugins.nasmkit.run_args` (set with `nasmkit:set-run-arguments`) is used by Shift+F5 and run on save ([[Lite XL - Tests and Output]]) and by the debugger in the editor, not by F5. To run it in a terminal with arguments or redirected input, run it there yourself: `./build/prog arg1 < input.txt`.

## Debugging (F9, Shift+F9)

- **F9** runs `edb --run /path/to/build/prog` in the source directory. edb opens with the program loaded and stopped at its first stop point (by default the program's entry point; edb's preferences can change this).
- **Shift+F9** opens a terminal running [[nkgdb]] `-t /path/to/build/prog`: gdb in TUI mode (source window) with Intel syntax and the `nk-*` commands (`nk-regs`, `nk-macro`, `nk-why` ...; `nk-help` lists them). With no breakpoints set, type `break _start` or `break main`, then `run`. With breakpoints set by F8 (below), gdb starts with all of them set and runs to the first; the command it runs looks like this:
  ```text
  /path/to/nasmkit/tools/nkgdb -t -b '/home/you/asm/app/src/ui.asm:42' -b '/home/you/asm/app/src/list.asm:17' '/home/you/asm/app/build/app'
  ```
- **edb** has no command-line option for breakpoints, so F9 turns the F8 breakpoints into code addresses with [[Debugging with edb and gdb#Breakpoints on source lines: nkaddr|nkaddr]], lists them in the log (`nasmkit: edb breakpoint 0x401234  ui.asm:42  ui_run+20`) and copies them to the clipboard: in edb press Ctrl+G, paste, F2.

### Breakpoints (F8)

F8 toggles a breakpoint on the line with the cursor; a red square in the gutter marks it, and Lite XL's log (command `Core: Open Log`) gets `nasmkit: breakpoint set at ui.asm:42` (or `removed`). Breakpoints belong to the file and line and follow your edits like the error marks: lines inserted or deleted above a breakpoint move it, and deleting its own line removes it. They are kept between sessions in `~/.config/lite-xl/nasmkit_breakpoints.lua` (written when you set or remove one and when you save the file). They are passed to gdb as `FILE:LINE` with the full path ([[Debugging with edb and gdb#Always name the file in a line breakpoint]]). Command `nasmkit:clear-breakpoints` removes them all.

Both build first, so the debugger always sees the current code. [[Debugging with edb and gdb]] covers both debuggers.

## Help on the word under the cursor (F1)

F1 takes the word at the cursor (letters, digits and `_ . @ $ ?`, so `.while` and `Item.done` count as one word) and opens its note from the documentation vault in a new tab; the note's first sentence appears in the status bar:

```text
print: Format text and numbers, like C's `printf`, and write the result to stdout in one go.
```

How the note is found:
- On first use the plugin reads every note under `ROOT/docs` and records its file name and the names in its `aliases:` (so `SAL` finds the `SHL` note, `.if` the `if` note, `nk_read_file` the library note).
- When a name has several notes, macro notes (`04 Macros`) win over instruction notes (`11 Instructions`), which win over the rest.
- Matching ignores case (`mov` finds `MOV`). If the whole word has no note, a leading `.` is dropped, then everything from the first `.` on (`Item.done` → `Item`).
- No note: `nasmkit: no note for 'xyz' (docs: …)`.

After adding or renaming notes, run `nasmkit:reload-docs` (or restart Lite XL).

## The syntax of the macro you are typing

With the caret on a line that starts with a nasmkit macro, the status bar shows the macro's syntax from its note, so the order of the arguments is always in view:

```text
str_eq A, B   F1: help
```

A macro with several forms shows them separated by `|` (`sys_open PATH, FLAGS   |   sys_open PATH, FLAGS, MODE`). On a line with an error or warning the status bar shows that message instead. Clicking the hint opens the note (as F1 does).

## Go to definition (F12)

F12 searches for the definition of the word at the cursor in every `.asm` and `.inc` file of the project (the directory with `nkproject` above the file, or else the file's own directory; `build/` and hidden directories are skipped) and in nasmkit's `include/` directory. A line counts as a definition if it is one of:

| Form | Example |
|---|---|
| a label | `loop_start:` |
| a proc or cfunc | `proc list_add, text, len` |
| a macro | `%macro print 1-11.nolist` |
| a single-line macro or constant | `%define MAX_LEN 768`, `%assign n 3`, `COLS equ 12` |
| data without a colon | `msg db "hi", 10`, `buf resb 64`, `table times 8 dq 0`, `font incbin "font.bin"` |
| a struc | `struc Item` |
| a [[cstr]] | `cstr title, "Snake"` |
| an `extern` declaration | `extern list_add` (used only when there is no real definition) |

- One result: the file opens at that line. Several: a list appears (`file:line  text`); type to filter, Enter to jump.
- A word starting with `.` is a local label: only the current file is searched, between the label, `proc`, `cfunc` or `testcase` above the caret and the next one.
- `Struct.field` (`Item.done`): if the field itself is not found, F12 goes to the struc (`struc Item`).
- No result: `nasmkit: no definition of 'xyz' found`.

## Outline (Ctrl+Alt+O)

A list of the current file's `proc`s, `cfunc`s, top-level labels, `%macro`s and `struc`s, each with its line number. Type to filter, Enter to jump. Local labels (`.loop`) are not listed.

## Autocomplete

Lite XL's autocomplete offers every nasmkit macro and every x86 instruction that has a note (over 500 names), with the note's first sentence as the description, in `.asm` and `.inc` files, alongside the words already in your files.

## Syntax highlighting for .inc files

Lite XL's x86 assembly syntax (from the bundled `language_assembly_x86` plugin, included in the "addons" AppImage) only applies to `.asm`, `.s` and `.S` files. The nasmkit plugin adds `.inc` and `.mac` to it, so nasmkit's include files and your own macro files are highlighted too.

## Configuration

The plugin's settings and their defaults (the theme is described [[#The energy-green theme|below]]):

| Setting | Default | Meaning |
|---|---|---|
| `config.plugins.nasmkit.root` | found by itself (below) | where nasmkit is; the plugin runs `ROOT/tools/nkbuild` and `ROOT/tools/nknew` and reads `ROOT/docs` |
| `config.plugins.nasmkit.terminal` | `{ "xfce4-terminal", "-x" }` | the command that opens a terminal; the program to run is appended as `sh -c "..."` |
| `config.plugins.nasmkit.build_on_save` | `false` | `true`: saving a `.asm`/`.inc` file builds it in the background ([[#Build on save]]) |
| `config.plugins.nasmkit.build_on_save_delay` | `0.3` | seconds after the last save before that build starts |
| `config.plugins.nasmkit.theme` | `"energy-green"` | the colour theme, or `false` ([[#The energy-green theme]]) |

The feature files add their own settings, described in their notes:

| Setting | Default | Note |
|---|---|---|
| `run_args` | `""` | [[Lite XL - Tests and Output#Settings]] (also used by the debugger) |
| `panel_timeout` | `10` | [[Lite XL - Tests and Output#Settings]] |
| `run_on_save` | `false` | [[Lite XL - Tests and Output#Settings]] |
| `live_lint`, `live_lint_delay` | `true`, `0.7` | [[Lite XL - Live Lint#Commands and settings]] |
| `hover`, `hover_delay`, `search_max` | `true`, `0.5`, `2000` | [[Lite XL - Symbols and Search#Settings]] |
| `format_args`, `snippets_file`, `snippet_files` | `{}`, `USERDIR/nasmkit_snippets.lua`, `{ "%.asm$", "%.inc$", "%.s$" }` | [[Lite XL - Formatting and Snippets]] |
| `machine_code`, `machine_code_column`, `machine_code_bytes` | `false`, `48`, `8` | [[Lite XL - Machine Code and Macros#Settings]] |
| `gdb`, `debug_line_color`, `debug_condition_color` | `"gdb"`, `{ 70, 130, 210, 80 }`, `{ 240, 200, 60, 255 }` | [[Lite XL - Debugging in the Editor#Settings]] |

(All are fields of `config.plugins.nasmkit`.)

The plugin finds `nkbuild` **only** through `root`; it does not search your `PATH`. Unless you set it, `root` is the first of these that contains `include/syscalls.inc`:

1. `$NASMKIT_HOME`
2. `~/.local/share/nasmkit` (where `make install` puts the kit)
3. `/usr/local/share/nasmkit` (`make install PREFIX=/usr/local`)
4. `/usr/share/nasmkit` (the Debian package)
5. `~/development/nasmkit`

See [[Installation and Toolchain#Installing the kit]].

Override them in `~/.config/lite-xl/init.lua` (Lite XL's user module; open it with the command `Core: Open User Module`):

```lua
local config = require "core.config"

config.plugins.nasmkit = {
  root = "/home/you/src/nasmkit",
  terminal = { "gnome-terminal", "--" },
}
```

You may set only some of them; the others keep their defaults. Common terminal prefixes:

| Terminal | `terminal = ` |
|---|---|
| XFCE Terminal | `{ "xfce4-terminal", "-x" }` |
| GNOME Terminal | `{ "gnome-terminal", "--" }` |
| Konsole | `{ "konsole", "-e" }` |
| xterm | `{ "xterm", "-e" }` |
| kitty | `{ "kitty" }` |
| Alacritty | `{ "alacritty", "-e" }` |

### Changing the keys

Bind any command to another key in `init.lua`:

```lua
local keymap = require "core.keymap"

keymap.add({ ["ctrl+b"] = "nasmkit:build" })
keymap.add({ ["ctrl+r"] = "nasmkit:run" })
```

## When the plugin does not work

| Symptom | Cause and fix |
|---|---|
| F7 does nothing, no `nasmkit:` message | The plugin is not loaded. Check that `~/.config/lite-xl/plugins/nasmkit.lua` exists and the symlink target is right: `ls -l ~/.config/lite-xl/plugins/`. Restart Lite XL. Errors from loading plugins are in the log: command `Core: Open Log`. |
| `nasmkit: cannot run /…/tools/nkbuild`, or the build fails at once | `root` is wrong. Set `config.plugins.nasmkit.root`. |
| F5 or Shift+F9 opens nothing (or `nasmkit: could not start xfce4-terminal`) | That terminal is not installed. Set `config.plugins.nasmkit.terminal`. |
| F9 opens nothing (or `nasmkit: could not start edb`) | Install `edb-debugger`. |
| F1 opens nothing, `no note for ...` for every word | `root` has no `docs/` (an old install?); run `make install` again or set `root`. After adding notes: `nasmkit:reload-docs`. |
| `.inc` files are not highlighted | The `language_assembly_x86` plugin is missing (use the "addons" AppImage, or install the plugin). |
| A warning `Using CommandView:enter in a deprecated way` in the log | Lite XL prints this when *some* plugin uses the pre-2.1 prompt API. The current `nasmkit.lua` uses the new API, so the warning comes from another plugin or from an old copy of `nasmkit.lua` (a copied file instead of the symlink). See [[Troubleshooting#Lite XL deprecation warnings (CommandView)]]. |

## How the plugin is tested

`make test` starts a real Lite XL headless (SDL's dummy video driver, `SDL_VIDEODRIVER=dummy`) with the plugin and a test plugin, `tests/lite-xl/plugin_test.lua`, that drives it like a user: F12 into another file of `apps/todo`, F12 on a struct field, F1 on `print`, the outline, autocomplete names, a breakpoint, and an F7 build of a project file. It then builds a file with a deliberate error and an unsized `mov` and checks the marks (lines, severity, messages, the status bar text), F4/Shift+F4, marks following inserted and deleted lines, a linker error, clearing, and build on save (a failing and a fixed save, three quick saves giving one build, a lone `.inc` building nothing). A second run with a theme set in `init.lua` checks that the plugin then leaves the colours alone. Each feature file has its own test plugin, run in its own headless Lite XL: `run_test.lua`, `live_test.lua`, `symbols_test.lua`, `edit_test.lua`, `listing_test.lua`, `debug_test.lua` (a real gdb session), plus `toolbox_test.lua` (the panels and helpers the feature files share) and `fixes_test.lua` (bugs found earlier). They run only when a `~/bin/LiteXL*.AppImage` and `luac5.4` (Debian package `lua5.4`) are present; otherwise it is skipped with the reason. On GitHub the test workflow downloads the official AppImage, so these tests run on every push too ([[Running the Tests#On GitHub]]).


## The energy-green theme

The plugin brings its own colour theme, **energy-green**: neon green on black, after the colours of a well-known green-and-black energy drink can. It is applied while Lite XL still has its stock colours, so it is the default for nasmkit, but a theme you load yourself in `~/.config/lite-xl/init.lua` (for example `core.reload_module("colors.summer")`) always wins: `init.lua` runs before plugins, and the plugin leaves changed colours alone.

![The energy-green theme on code from the Snake game](../attachments/energy-green.png)

*(A rendering of the theme's colours on code from the Snake game, made with the same token rules as Lite XL's x86 highlighter.)*

| Colour | Used for | Contrast on the background |
|---|---|---|
| `#8fd400` bright green | instructions, `%` directives | 10.9 : 1 |
| `#d6f59a` pale lime | registers | 16.3 : 1 |
| `#b6ff2e` neon | labels, the caret | 16.3 : 1 |
| `#5fa316` deep green | `db`, `equ`, and nasmkit's macros (`proc`, `.if`, `print` ...) | 6.3 : 1 |
| `#f2f5ee` white | numbers | 17.9 : 1 |
| `#d9e85f` yellow-green | strings | 14.7 : 1 |
| `#73806a` olive grey | comments | 4.7 : 1 |
| `#c4ccbd` light grey | everything else | 11.9 : 1 |

The plugin also teaches the x86 highlighter every nasmkit macro name, so `proc`, `endproc`, `uses`, `.if`, `print` and the rest are coloured as assembler words (the syntax category `keyword2`, which every theme defines) instead of plain names.

Settings, in `init.lua`:

```lua
config.plugins.nasmkit = { theme = false }            -- keep Lite XL's colours
config.plugins.nasmkit = { theme = "dracula" }        -- or any theme in a colors folder
```

`make install-editor` also links the theme into `~/.config/lite-xl/colors/`, so it can be picked by name anywhere: `core.reload_module("colors.energy-green")`.

## See also
- [[Lite XL - Live Lint]]
- [[Lite XL - Symbols and Search]]
- [[Lite XL - Formatting and Snippets]]
- [[Lite XL - Debugging in the Editor]]
- [[Lite XL - Machine Code and Macros]]
- [[Lite XL - Tests and Output]]
- [[Multi-file Projects]]
- [[Your First Program]]
- [[Building with nkbuild]]
- [[Starting a Program with nknew]]
- [[Debugging with edb and gdb]]
- [[Installation and Toolchain]]
