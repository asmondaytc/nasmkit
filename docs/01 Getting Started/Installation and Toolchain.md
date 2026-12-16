---
tags: [getting-started]
---
# Installation and Toolchain

What nasmkit needs, how to install it on Debian, and how to check that every piece works. After this note, go to [[Your First Program]].

## What each tool does

| Tool | Debian package | Used for |
|---|---|---|
| `nasm` | `nasm` | the assembler: turns `.asm` into an object file (`.o`) with DWARF debug info |
| `ld` | `binutils` | the linker for programs that start at `_start` and use no C library |
| `gcc` | `gcc` | the linker driver for programs with `main` that use libc or a C library (it adds the C start-up code) |
| `make` | `make` | builds `libnasmkit.a` and the examples, runs the tests |
| `pkg-config` | `pkg-config` | tells [[Building with nkbuild\|nkbuild]] which `-l` flags ncurses, GTK and SDL2 need |
| `gdb` | `gdb` | terminal debugger, with a source/register view (`gdb -tui`) |
| `edb` | `edb-debugger` | graphical debugger, in the style of OllyDbg |
| ncurses headers + libs | `libncurses-dev` | the [[ncurses.inc]] layer |
| GTK 3 headers + libs | `libgtk-3-dev` | the [[gtk.inc]] layer (also brings Cairo) |
| SDL2 headers + libs | `libsdl2-dev` | the [[sdl2.inc]] layer |
| Lite XL | AppImage | the editor, with the nasmkit plugin (see [[Lite XL Workflow]]) |

`objdump` (in `binutils`) is also useful: `objdump -d -M intel build/prog` shows the machine code a program assembled to.

## Install the packages

```sh
sudo apt install nasm binutils gcc make gdb edb-debugger pkg-config \
                 libncurses-dev libgtk-3-dev libsdl2-dev
```

Only `nasm`, `binutils` and `make` are needed for pure system-call programs. The library packages are only needed for the layers that use them, but `make` builds every example, so install them all unless you have a reason not to.

> [!note] NASM version
> nasmkit is tested with **NASM 3.01**. NASM 2.16 assembles most of it, but NASM 3 behaves differently in places (it warns about implicit `default abs`, and it guesses operand sizes instead of reporting "operation size not specified": see [[Troubleshooting#Unsized memory operands (operation size not specified)]]). Use NASM 3 so that what you see matches these notes.

## Get nasmkit

nasmkit lives in one directory. The Lite XL plugin expects `~/development/nasmkit` unless you configure another path (see [[Lite XL Workflow#Configuration]]).

```sh
cd ~/development/nasmkit
make            # builds build/libnasmkit.a and every program in examples/
make test       # builds everything again and checks each layer
```

The tools in `tools/` find the rest of nasmkit relative to their own location, so they work from any directory and through symlinks. To type `nkbuild` instead of `~/development/nasmkit/tools/nkbuild`, add the directory to your `PATH`:

```sh
# bash / zsh: ~/.bashrc or ~/.zshrc
export PATH="$HOME/development/nasmkit/tools:$PATH"
```

```sh
# fish: once, at the prompt
fish_add_path ~/development/nasmkit/tools
```

Or symlink the two tools into a directory already on your `PATH`:

```sh
ln -s ~/development/nasmkit/tools/nkbuild ~/development/nasmkit/tools/nknew ~/bin/
```

## Lite XL

Lite XL ships as an AppImage. The "addons" build includes the `language_assembly_x86` syntax plugin that nasmkit builds on.

1. Put the AppImage in `~/bin` and make it executable:
   ```sh
   chmod +x ~/bin/LiteXL-v2.1.8-addons-x86_64.AppImage
   ln -s ~/bin/LiteXL-v2.1.8-addons-x86_64.AppImage ~/bin/lite-xl   # optional short name
   ```
2. AppImages need FUSE 2. On current Debian that is the `libfuse2t64` package. Without it, run the AppImage with `--appimage-extract-and-run`.
3. Install the plugin as a **symlink**, so that it updates when nasmkit does:
   ```sh
   mkdir -p ~/.config/lite-xl/plugins
   ln -s ~/development/nasmkit/editor/lite-xl/nasmkit.lua ~/.config/lite-xl/plugins/
   ```
4. Start Lite XL, open a `.asm` file and press F7. The status bar shows `nasmkit: built ...`. If nothing happens, see [[Lite XL Workflow#When the plugin does not work]].

The plugin opens programs in `xfce4-terminal` by default. For another terminal, set `config.plugins.nasmkit.terminal` ([[Lite XL Workflow#Configuration]]).

## Check the versions

```sh
nasm -v
ld -v
gcc --version | head -1
make --version | head -1
gdb --version | head -1
edb --version
pkg-config --modversion ncursesw gtk+-3.0 sdl2
```

On the machine these notes were written on:

```text
NASM version 3.01
GNU ld (GNU Binutils for Debian) 2.47.50.20261204
gcc (Debian 16.2.0-8) 16.2.0
GNU Make 4.4.1
GNU gdb (Debian 18.1-3) 18.1
edb version: 1.3.0
6.6.20260608
3.24.52
2.32.74
```

SDL2 2.32 here is `sdl2-compat` (SDL2's API on top of SDL3); nasmkit works with either.

## Check that everything works

```sh
cd ~/development/nasmkit
make test
```

The last line should read `N passed, 0 failed, 0 skipped`. Two GTK tests are skipped when there is no display (for example over plain SSH). [[Running the Tests]] explains each check.

## Debugger permissions

Debian allows a debugger to control the programs it starts. If `/proc/sys/kernel/yama/ptrace_scope` is `1` or higher (common on Ubuntu), `edb --run` and `gdb ./prog` still work, but **attaching** to an already-running process (`edb --attach PID`, `gdb -p PID`) needs root. See [[Troubleshooting#edb or gdb cannot attach (ptrace)]].

```sh
cat /proc/sys/kernel/yama/ptrace_scope    # 0 = no restriction
```

## See also
- [[Your First Program]]
- [[Building with nkbuild]]
- [[Lite XL Workflow]]
- [[Debugging with edb and gdb]]
- [[Running the Tests]]
