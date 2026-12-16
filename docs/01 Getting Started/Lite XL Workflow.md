---
tags: [getting-started, editor]
---
# Lite XL Workflow

The nasmkit plugin for Lite XL (`editor/lite-xl/nasmkit.lua`) builds, runs and debugs the `.asm` file you are editing with one key, jumps to the first error, and highlights `.inc` files as assembly. This note describes everything the plugin does. Installation is in [[Installation and Toolchain#Lite XL]].

## Keys and commands

| Key | Command | What it does |
|---|---|---|
| F7 | `nasmkit:build` | save, then build the current file with nkbuild ([[Building with nkbuild]]) |
| F5 | `nasmkit:run` | build, then run the program in a terminal |
| F9 | `nasmkit:debug-edb` | build, then open the program in edb |
| Shift+F9 | `nasmkit:debug-gdb` | build, then run `gdb -q -tui` on it in a terminal |
| Ctrl+F7 | `nasmkit:show-log` | open the full output of the last build |
| Ctrl+Alt+N | `nasmkit:new-program` | new program or project from a template (see [[Starting a Program with nknew]]) |

The commands are also in the command palette (Ctrl+Shift+P): type `nasmkit`.

Build, run and debug work on the **active document**, which must be a saved file ending in `.asm`. Otherwise the status bar says `nasmkit: current view is not a saved file` or `nasmkit: notes.txt is not a .asm file`.

## Building (F7)

1. Every modified document that has a file name is saved, not only the current one. An edited `.inc` file is saved too, so the build sees it.
2. `nkbuild FILE.asm` runs in the background, in the file's directory. The editor stays usable. Pressing F7 again while it runs shows `nasmkit: a build is already running`.
3. All output (stdout and stderr together) is written to the build log.
4. On success the status bar shows `nasmkit: built /path/to/build/prog`.
5. On failure it shows the first line that contains `error:` or `fatal:` (or, for a link failure, `undefined reference`), then `(Ctrl+F7 for full log)`, and the cursor jumps to that error.

### Jumping to the error

The plugin looks for the first line of the form `FILE.ext:LINE: error:` or `FILE.ext:LINE: fatal:`, which is how NASM reports errors. `fatal:` is what [[proc.inc]]'s checks print (`fatal: .endif without a matching .if`). It opens that file (if it is not the current one) and moves the cursor to the line. An error inside an include file therefore opens the include file.

Things that are **not** jumped to:

- warnings (`FILE:LINE: warning: ...`). The build succeeds and the warning is only in the log. Some NASM warnings matter, for example `signed dword exceeds bounds` (see [[Troubleshooting#signed dword exceeds bounds]]). Look at the log with Ctrl+F7 after a build that printed more than usual.
- linker errors (`undefined reference to ...`). They have a different format. The status bar shows the first `undefined reference` line (or, failing that, the last line of output); the details are in the log.

### The build log (Ctrl+F7)

The full output of the last build is kept in `~/.config/lite-xl/nasmkit_last_build.log` and Ctrl+F7 opens it as a document. It contains the `nasm` and `ld`/`gcc` command lines, every warning and error, and the `built:` line. If no build has run yet, the status bar says `nasmkit: no build log yet`.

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

The program gets no command-line arguments. To pass arguments or redirect input, run it from a terminal yourself: `./build/prog arg1 < input.txt`.

## Debugging (F9, Shift+F9)

- **F9** runs `edb --run /path/to/build/prog` in the source directory. edb opens with the program loaded and stopped at its first stop point (by default the program's entry point; edb's preferences can change this).
- **Shift+F9** opens a terminal running `gdb -q -tui /path/to/build/prog`. Type `break _start` or `break main`, then `run`.

Both build first, so the debugger always sees the current code. [[Debugging with edb and gdb]] covers both debuggers.

## Syntax highlighting for .inc files

Lite XL's x86 assembly syntax (from the bundled `language_assembly_x86` plugin, included in the "addons" AppImage) only applies to `.asm`, `.s` and `.S` files. The nasmkit plugin adds `.inc` and `.mac` to it, so nasmkit's include files and your own macro files are highlighted too.

## Configuration

The plugin has two settings. Defaults:

| Setting | Default | Meaning |
|---|---|---|
| `config.plugins.nasmkit.root` | `~/development/nasmkit` | where nasmkit is; the plugin runs `ROOT/tools/nkbuild` and `ROOT/tools/nknew` |
| `config.plugins.nasmkit.terminal` | `{ "xfce4-terminal", "-x" }` | the command that opens a terminal; the program to run is appended as `sh -c "..."` |

The plugin finds `nkbuild` **only** through `root`; it does not search your `PATH`. If nasmkit is somewhere else, set `root`.

Override them in `~/.config/lite-xl/init.lua` (Lite XL's user module; open it with the command `Core: Open User Module`):

```lua
local config = require "core.config"

config.plugins.nasmkit = {
  root = "/home/you/src/nasmkit",
  terminal = { "gnome-terminal", "--" },
}
```

You may set only one of the two; the other keeps its default. Common terminal prefixes:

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
| `.inc` files are not highlighted | The `language_assembly_x86` plugin is missing (use the "addons" AppImage, or install the plugin). |
| A warning `Using CommandView:enter in a deprecated way` in the log | Lite XL prints this when *some* plugin uses the pre-2.1 prompt API. The current `nasmkit.lua` uses the new API, so the warning comes from another plugin or from an old copy of `nasmkit.lua` (a copied file instead of the symlink). See [[Troubleshooting#Lite XL deprecation warnings (CommandView)]]. |

## See also
- [[Multi-file Projects]]
- [[Your First Program]]
- [[Building with nkbuild]]
- [[Starting a Program with nknew]]
- [[Debugging with edb and gdb]]
- [[Installation and Toolchain]]
