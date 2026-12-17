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

Only `nasm`, `binutils` and `make` are needed for pure system-call programs. The library packages (`libncurses-dev`, `libgtk-3-dev`, `libsdl2-dev`) are optional: they are only needed for the layers that use them. Without one, `make` builds everything else and prints a line like `skipping examples/gtk_hello: no gtk+-3.0`, and `make test` skips the checks of the programs that need it ([[Running the Tests#Optional libraries and skipped checks]]). Install them all unless you have a reason not to. `lua5.4` is optional too: `make test` uses its `luac5.4` to check the Lite XL plugin.

> [!note] NASM version
> nasmkit is tested with **NASM 3.01**. NASM 2.16 assembles most of it, but NASM 3 behaves differently in places (it warns about implicit `default abs`, and it guesses operand sizes instead of reporting "operation size not specified": see [[Troubleshooting#Unsized memory operands (operation size not specified)]]). Use NASM 3 so that what you see matches these notes.

## Check what is installed: nkcheck

`tools/nkcheck` checks every program and library nasmkit uses and names the Debian package for each one that is missing. Run it first on a new machine:

```text
$ tools/nkcheck
nasmkit requirements:
  MISSING  nasm             (sudo apt install nasm)
  OK       ld              
  OK       addr2line       
  OK       objcopy         
  OK       gcc             
  OK       make            
  OK       python3         
  OK       pkg-config      
debugging and editing:
  OK       gdb             
  missing  edb              (optional: sudo apt install edb-debugger)
  OK       Lite XL         
libraries for the optional layers:
  OK       ncursesw        
  OK       gtk+-3.0        
  OK       sdl2            
Install the MISSING items above.
$ echo $?
1
```

`MISSING` (capitals) is required; `missing` is optional (debuggers, the editor, the libraries for [[ncurses.inc]], [[gtk.inc]] and [[sdl2.inc]]). With everything present the last line is `All required tools are present.` and the exit status is 0. It also notes a NASM older than 3.x. `addr2line` and `objcopy` (binutils) are needed for [[crash_report]] and for nkbuild's symbol clean-up.

## Get nasmkit

nasmkit is one directory: a source checkout such as `~/development/nasmkit`. Build and test it there:

```sh
cd ~/development/nasmkit
make            # builds build/libnasmkit.a and every program in examples/
make test       # builds everything again and checks each layer
```

You can use it straight from the checkout, or install it (next section). The version is in the file `VERSION` (`0.5.0`); what changed is in `CHANGELOG.md`.

### Using the checkout directly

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

### Installing the kit

`make install` copies the kit out of the checkout, so it no longer depends on where the checkout is (or whether it still exists):

| Command | What it does |
|---|---|
| `make install` | the kit (include files, library, tools, templates, docs, the course programs, the editor plugin) to `~/.local/share/nasmkit`; the commands linked into `~/.local/bin`: the tools [[nk]], `nkbuild`, `nknew`, `nktest`, `nkaddr`, [[nkgdb]], [[nklint]], `nkerrors`, [[nklist]], [[nkfmt]], and the programs [[Application - seek\|seek]], [[Application - ff\|ff]], [[Application - dupes\|dupes]], [[Application - nkdu\|nkdu]] and `nkview` ([[Application - view]]; Debian's vim already has a `view`) |
| `make install PREFIX=/opt/nk` | the same under another prefix (`PREFIX/share/nasmkit`, `PREFIX/bin`); `/usr/local` needs `sudo` |
| `make uninstall [PREFIX=...]` | removes both again |
| `make deb` | a Debian package, `nasmkit_VERSION-1_amd64.deb`: the kit in `/usr/share/nasmkit`, the same commands and programs in `/usr/bin`. Install it with `sudo apt install ./nasmkit_0.5.0-1_amd64.deb` (apt also installs `nasm`, `binutils`, `gcc`, `make`, `python3`, `pkg-config` and `libncursesw6` (for nkview) if they are missing, recommends `gdb`, `tmux` and `libncurses-dev`, and suggests `edb-debugger`, `libgtk-3-dev` and `libsdl2-dev`); the programs in it are stripped. Remove it with `sudo apt remove nasmkit` |
| `make install-editor` | links the Lite XL plugin from the checkout into `~/.config/lite-xl/plugins` and the theme into the `colors` directory next to it (`LITEXL_PLUGINS=...` for another directory) |
| `make install-editor EDITOR_KIT=~/.local/share/nasmkit` | the same, linked to the installed kit, so the checkout can be deleted |
| `make dist` | `nasmkit-VERSION.tar.gz` to copy to another machine: the last commit in a git checkout, the current files otherwise |

```text
$ make install
...
installed nasmkit 0.5.0 in /home/you/.local/share/nasmkit
commands in /home/you/.local/bin: nk nkbuild nknew nktest nkaddr nkgdb nklint nkerrors nklist nkfmt and the programs dupes ff nkdu nkview seek (is /home/you/.local/bin on your PATH?)
$ ls ~/.local/share/nasmkit
bin  build  CHANGELOG.md  course  docs  editor  include  LICENSE  README.md  templates  tools  VERSION
$ make uninstall
removed nasmkit from /home/you/.local
```

The installed kit has the same layout as the checkout, minus the sources of the library and the apps (their programs are in `bin/`, built by `make install` with `make apps`): `build/libnasmkit.a` is copied ready-made, and the installed nkbuild uses it as it is ([[Building with nkbuild#The installed kit]]). `make install` first removes an older installed copy. Re-run it after updating the checkout.

On another machine: `make dist`, copy the tarball, unpack it, `tools/nkcheck`, `make`, `make install`. In a git checkout `make dist` packs the last commit; in an unpacked tarball it packs the files as they are (without `build/`).

### Where the tools and the editor look

- The tools (`nk`, `nkbuild`, `nknew` ...) find the kit relative to their own real location (they follow the symlink in `bin/`), so an installed `nkbuild` uses the installed headers and library.
- The Lite XL plugin uses the first of `$NASMKIT_HOME`, `~/.local/share/nasmkit`, `/usr/local/share/nasmkit`, `/usr/share/nasmkit` (the Debian package) and `~/development/nasmkit` that contains `include/syscalls.inc`, unless `config.plugins.nasmkit.root` is set ([[Lite XL Workflow#Configuration]]). Set `NASMKIT_HOME` to use a kit somewhere else.

## Lite XL

Lite XL ships as an AppImage. The "addons" build includes the `language_assembly_x86` syntax plugin that nasmkit builds on.

1. Put the AppImage in `~/bin` and make it executable:
   ```sh
   chmod +x ~/bin/LiteXL-v2.1.8-addons-x86_64.AppImage
   ln -s ~/bin/LiteXL-v2.1.8-addons-x86_64.AppImage ~/bin/lite-xl   # optional short name
   ```
2. AppImages need FUSE 2. On current Debian that is the `libfuse2t64` package. Without it, run the AppImage with `--appimage-extract-and-run`.
3. Install the plugin as a **symlink**, so that it updates when nasmkit does (`make install-editor` in the checkout does exactly this):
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

The last line should read `N passed, 0 failed, 0 skipped`. Two GTK tests are skipped when there is no display (for example over plain SSH); the checks of programs that need a library you did not install, and the Lite XL plugin tests without the AppImage or `luac5.4`, are skipped too, each with its reason. [[Running the Tests]] explains each check.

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
