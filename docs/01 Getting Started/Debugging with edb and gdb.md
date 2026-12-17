---
tags: [getting-started, debugging]
---
# Debugging with edb and gdb

Every program built with [[Building with nkbuild|nkbuild]] has DWARF debug info, so both debuggers know which source line each instruction came from. Because every nasmkit macro is `.nolist`, a macro call such as `print_udec rbx` counts as **one** source line: stepping over it is one step, not a walk through `io.inc` (see [[Debug Info and .nolist Macros]]).

- **gdb** runs in a terminal. With `-tui` it shows source, disassembly and registers in panes. All the sessions below are real `gdb -batch` runs.
- **edb** is a graphical debugger with disassembly, registers, stack and memory always on screen. It works at the instruction level.

From Lite XL: Shift+F9 opens gdb through [[nkgdb]] in TUI mode (stopped at the breakpoints you set with F8), F9 opens edb ([[Lite XL Workflow#Debugging (F9, Shift+F9)]]).

`tools/nkgdb` is gdb already set up for nasmkit, with extra commands that know about macros, the heap, Vecs and Maps, and that explain crashes: see [[#nkgdb: gdb with nasmkit commands]]. Everything below works the same in plain gdb and in nkgdb.

## First: crash reports

Before starting a debugger, let the program tell you where it crashed. Put [[crash_report]] at the start of the program (the `structured`, `cli`, `worker`, `server` and `project` templates and every application except `ff` and `httpd` already have it); a crash then prints the file, the line, its text and the procs that called it:

```text

*** crash: SIGSEGV (invalid memory access) at address 0x0
  at crash.asm:9 in find_item
      9 |     mov rax, [rbx]              ; crashes when list is 0
  called from crash.asm:14 in lookup
  called from crash.asm:18 in run
  called from crash.asm:23 in _start
registers:
  ...
```

Often that is enough. When it is not (you need the values *before* the crash, or the program misbehaves without crashing), use gdb: set a breakpoint a few lines earlier and step. See [[Troubleshooting#Reading a crash report]].

### Function names in backtraces

NASM's macros create internal labels such as `..@123.next0` (every `.if`, loop and `print` literal has some). They are real symbols, so gdb and addr2line used to name a crash "in ..@86.next0" instead of the proc. [[Building with nkbuild|nkbuild]] now removes them after linking, together with local labels such as `scan.loop` (`objcopy --wildcard --strip-symbol='..@*' --strip-symbol='*.*'`); the debug line information is untouched, so break on `file:line` rather than on a local label. A backtrace names the procs:

```text
#0  divide () at /home/you/asm/c.asm:18
#1  0x00000000004010e6 in run () at /home/you/asm/c.asm:39
#2  0x000000000040115b in _start () at /home/you/asm/c.asm:52
```

Procs (and [[cfunc]]s) keep the standard `rbp` frame chain, which is what lets `bt` (and [[crash_report]]) walk from a crash back through the callers.

## Memory bugs: NK_HEAP_DEBUG=1

A program that uses [[mem_alloc]] (directly, or through [[vec.inc]] and [[map.inc]]) and misbehaves in strange places may be writing to a block it already freed, or past the end of one. Run it once with `NK_HEAP_DEBUG=1`:

```sh
NK_HEAP_DEBUG=1 ./build/prog
```

Every block then gets pages of its own with an inaccessible page right after it and freed blocks lose all access, so the bad read or write crashes at once, and with [[crash_report]] (or under gdb) you see the exact line. Nothing needs to be rebuilt. It is slow and uses much more memory, so use it for finding the bug only. Details: [[heap.inc#Debug mode: NK_HEAP_DEBUG=1]].

## Set up gdb once

gdb shows AT&T syntax by default (`mov $0x6,%rbx`). Make it show Intel syntax, as NASM uses, by adding this to `~/.gdbinit`:

```text
set disassembly-flavor intel
```

([[nkgdb]] sets this itself.)

## gdb: the essentials

The examples use `first.asm` from [[Your First Program]]:

```nasm
 8  _start:
 9      print_lit "Hello, assembly!", 10
10
11      mov rbx, 6                  ; rbx survives the macros below
12      imul rbx, rbx, 7            ; rbx = 42
13      print_lit "6 * 7 = "
14      print_udec rbx
15      print_nl
16
17      sys_exit 0
```

Start it:

```sh
gdb -q -tui ./build/first              # with the source window
gdb -q ./build/first                   # plain
gdb -q --args ./build/first one two    # with command-line arguments
```

| Command | Short | What it does |
|---|---|---|
| `break first.asm:11` | `b` | stop before line 11 of `first.asm` |
| `break _start` / `break main` / `break _start.loop` | | stop at a label; a local label `.loop` is called `PARENT.loop` (`break .loop` fails with `Function ".loop" not defined.`) |
| `run` | `r` | start the program (arguments may follow: `run a b < in.txt`) |
| `next` | `n` | run one source line; a macro is one line, and a `call` is stepped over |
| `step` | `s` | like `next`, but enter called functions (the `nk_*` routines, your own functions) |
| `finish` | | run until the current function returns |
| `stepi` / `nexti` | `si` / `ni` | one machine instruction (enter / step over `call`) |
| `continue` | `c` | run to the next breakpoint |
| `info registers` | `i r` | all general registers; `i r rax rbx` for some |
| `print $rbx`, `p/x $rbx` | `p` | one register, in decimal or hex |
| `x/s &label`, `x/8gx $rsp` | | examine memory ([[#Inspecting memory]]) |
| `info breakpoints`, `delete N` | `i b`, `d N` | list and remove breakpoints |
| `kill`, `quit` | `k`, `q` | stop the program, leave gdb |

Pressing Enter repeats the last command, so `n` then Enter Enter Enter walks through the program.

### Always name the file in a line breakpoint

`break 17` means "line 17 of the *current* source file", and before the program runs gdb does not know which file that is. In a `_start` program it may pick a library file:

```text
(gdb) break 17
Breakpoint 1 at 0x401040: file lib/io.asm, line 111.
```

Write `break first.asm:17` instead.

### A session: breakpoint, stepping, registers

```text
(gdb) break first.asm:11
Breakpoint 1 at 0x401013: file /home/you/asm/first.asm, line 11.
(gdb) run
Hello, assembly!

Breakpoint 1, _start () at /home/you/asm/first.asm:11
11	    mov rbx, 6                  ; rbx survives the macros below
(gdb) next
12	    imul rbx, rbx, 7            ; rbx = 42
(gdb) next
13	    print_lit "6 * 7 = "
(gdb) info registers rbx rip
rbx            0x2a                42
rip            0x40101c            0x40101c <_start+28>
(gdb) next
6 * 7 = 14	    print_udec rbx
(gdb) next
4215	    print_nl
(gdb) p $rbx
$1 = 42
(gdb) p/x $rbx
$2 = 0x2a
```

The program's own output is mixed into gdb's: `6 * 7 = ` appears just before the line `14 ...`, and `42` before `15 ...`. In `-tui` mode the program's output can scribble over the panes; press Ctrl+L to redraw.

Each `next` moved one source line, even over `print_lit` (seven instructions plus a `syscall`) and `print_udec` (a `call` into `libnasmkit.a`).

### Into the macro: stepi and step

To see what a macro does, step instruction by instruction. `x/4i $pc` shows the next instructions:

```text
(gdb) break _start
Breakpoint 1 at 0x401000: file /home/you/asm/first.asm, line 9.
(gdb) run
Breakpoint 1, _start () at /home/you/asm/first.asm:9
9	    print_lit "Hello, assembly!", 10
(gdb) x/4i $pc
=> 0x401000 <_start>:	push   0x1
   0x401002 <_start+2>:	push   0x402000
   0x401007 <_start+7>:	push   0x11
   0x401009 <_start+9>:	pop    rdx
(gdb) stepi
0x0000000000401002 in _start () at /home/you/asm/first.asm:9
9	    print_lit "Hello, assembly!", 10
```

That is the argument passing described in [[How Macro Arguments Are Passed]]: push the arguments, pop them into `rdi`, `rsi`, `rdx`.

`step` on a line with an io macro enters the library routine; `finish` comes back:

```text
14	    print_udec rbx
(gdb) step
nk_fput_udec () at lib/io.asm:149
149	    push rbx
(gdb) bt
#0  nk_fput_udec () at lib/io.asm:149
#1  0x0000000000401039 in _start () at /home/you/asm/first.asm:14
(gdb) finish
42_start () at /home/you/asm/first.asm:15
15	    print_nl
```

### What the registers show after a system call

`info registers` at line 14 of the program above, just after `print_lit "6 * 7 = "`:

```text
rax            0x8                 8
rbx            0x2a                42
rcx            0x40102f            4198447
rdx            0x8                 8
rsi            0x402011            4202513
rdi            0x1                 1
rbp            0x0                 0x0
rsp            0x7fffffffde40      0x7fffffffde40
r8             0x0                 0
r9             0x0                 0
r10            0x0                 0
r11            0x202               514
r12            0x0                 0
...
rip            0x40102f            0x40102f <_start+47>
eflags         0x202               [ IF ]
```

Read it as a lesson in [[Clobbered Registers]]: `rax` = 8 (bytes written), `rdi`/`rsi`/`rdx` = the `write` arguments (fd 1, buffer, length 8), `rcx` = the return address the `syscall` instruction saved (equal to `rip`), `r11` = the saved flags (0x202). Only `rbx` still holds our value.

## The TUI layouts

In `gdb -tui` (or after `tui enable`):

| Command | Shows |
|---|---|
| `layout src` | source + command window (the default) |
| `layout asm` | disassembly |
| `layout split` | source and disassembly |
| `layout regs` | registers above the current source or disassembly pane; changed registers are highlighted after each step |
| `tui reg general` | general registers in the register pane (`tui reg float`, `tui reg vector` for x87/SSE) |
| `focus cmd` / `focus src` | which pane the arrow keys scroll |
| Ctrl+X A | leave / re-enter TUI mode |
| Ctrl+L | redraw the screen |

`layout regs` together with `next` is the closest gdb gets to edb's view: step a line and watch which registers change.

## Inspecting memory

`x/NFU ADDRESS` shows N units of size U in format F.

| Size | Format |
|---|---|
| `b` byte, `h` 2 bytes, `w` 4 bytes, `g` 8 bytes | `x` hex, `d` signed decimal, `u` unsigned, `c` character, `s` string, `i` instruction |

Labels defined in assembly have no C type, so gdb wants either an address (`&label`) or a cast. With the program from [[Sections and Data]], stopped at line 40:

```text
(gdb) p counter
'counter' has unknown type; cast it to its declared type
(gdb) p (long)counter
$1 = 1
(gdb) x/gx &counter
0x404000 <counter>:	0x0000000000000001
(gdb) x/4xb &bytes
0x402000 <bytes>:	0x01	0x02	0x03	0xff
(gdb) x/2dh &words
0x402004 <words>:	1000	2000
(gdb) x/4gx &table
0x40201f <table>:	0x0000000000000007	0x0000000000000007
0x40202f:	0x0000000000000007	0x0000000000000007
(gdb) x/s &greeting
0x40201c <greeting>:	"Hi\n\a"
```

`x/s` reads until a zero byte. `greeting` is a pointer + length string with no terminator, so gdb ran on into the next data (the `\a` is the first byte of `table`, 7). Use `x/3c &greeting` (`72 'H'	105 'i'	10 '\n'`) for a string with a known length, or define it with [[cstr]], which adds the terminator. See [[Strings - Length vs NUL-terminated]].

A string whose address is in a register or in memory:

```text
(gdb) x/s $rsi
(gdb) x/s *(char **)($rsp + 8)          # argv[0] at _start
```

The stack at `_start`, started with `--args ./build/first hello`:

```text
(gdb) x/5gx $rsp
0x7fffffffde30:	0x0000000000000002	0x00007fffffffe298
0x7fffffffde40:	0x00007fffffffe2da	0x0000000000000000
0x7fffffffde50:	0x00007fffffffe2e0
(gdb) x/s *(char **)($rsp+8)
0x7fffffffe298:	"/home/you/asm/build/first"
(gdb) x/s *(char **)($rsp+16)
0x7fffffffe2da:	"hello"
(gdb) x/s *(char **)($rsp+32)
0x7fffffffe2e0:	"SHELL=/bin/bash"
```

`argc` = 2, then the `argv` pointers, a 0, then the environment: exactly the layout described in [[Program Entry - _start vs main]].

### Watching a variable

`watch` stops whenever a memory location changes. It can be set before `run`:

```text
(gdb) watch *(long *)&counter
Hardware watchpoint 1: *(long *)&counter
(gdb) run

Hardware watchpoint 1: *(long *)&counter

Old value = 0
New value = 1
_start () at /home/you/asm/data.asm:36
36	    print_lit "counter = "
```

gdb stops on the line **after** the one that changed the value (here line 35, `inc qword [counter]`).

## Catching a segfault

With [[crash_report]] installed, the crash report already shows this (see above). Without it, or to look around at the moment of the crash, run the program under gdb and let it crash. gdb stops at the faulting instruction and shows the source line:

```nasm
; crash.asm - reads through a null pointer
%include "io.inc"

section .text
global _start
_start:
    print_lit "about to crash", 10
    xor ebx, ebx                ; rbx = 0 (a null pointer)
    mov rax, [rbx]              ; segfault: address 0 is not mapped
    sys_exit 0
```

Outside the debugger (bash):

```text
about to crash
Segmentation fault         ./build/crash
exit status: 139
```

Inside:

```text
(gdb) run
about to crash

Program received signal SIGSEGV, Segmentation fault.
_start () at /home/you/asm/crash.asm:9
9	    mov rax, [rbx]              ; segfault: address 0 is not mapped
(gdb) bt
#0  _start () at /home/you/asm/crash.asm:9
(gdb) x/i $pc
=> 0x401015 <_start+21>:	mov    rax,QWORD PTR [rbx]
(gdb) p $rbx
$1 = 0
```

`bt` (backtrace) shows the chain of calls. If the crash is inside a C library function, the first frames are in the library and the first frame in your `.asm` file shows the call that led there. This is the typical picture of a misaligned stack:

```text
Program received signal SIGSEGV, Segmentation fault.
0x00007ffff7dfade7 in printf () from /usr/lib/x86_64-linux-gnu/libc.so.6
#0  0x00007ffff7dfade7 in printf () from /usr/lib/x86_64-linux-gnu/libc.so.6
#1  0x0000000000401149 in main () at /home/you/asm/align.asm:13
=> 0x7ffff7dfade7 <printf+39>:	movaps XMMWORD PTR [rsp+0x50],xmm0
```

A `movaps` with an `rsp` operand is the signature: see [[Stack Alignment]] and [[Troubleshooting#Segfault inside a C function]].

Common causes of a segfault in assembly:

| Symptom at the crash | Likely cause |
|---|---|
| `mov` from or to `[reg]` with `reg` = 0 or a small number | a null or uninitialised pointer; a register clobbered by a macro |
| `movaps ... [rsp+...]` inside a C function | stack not 16-byte aligned at a `call` ([[Stack Alignment]]) |
| crash at an odd address right after `ret` | the stack was not balanced (a `push` without a `pop`), so `ret` jumped to data |
| crash just after the last line of `_start` | no [[sys_exit]] at the end |
| crash inside C code that called your callback | the callback did not preserve `rbx`, `rbp`, `r12`–`r15` (use [[cfunc]]) |

## Debugging a program that uses C libraries

Programs with `main` start in the C library's start-up code, so break on `main`, not `_start`:

```text
$ gdb -q --args ./build/cmain x y
(gdb) break main
Breakpoint 1 at 0x401140: file /home/you/asm/cmain.asm, line 14.
(gdb) run
Breakpoint 1, main () at /home/you/asm/cmain.asm:14
14	cfunc main
(gdb) p $rdi
$1 = 3
(gdb) p (char*)*(char**)$rsi
$2 = 0x7fffffffe29a "/home/you/asm/build/cmain"
(gdb) next
15	    mov r12d, edi               ; argc
(gdb) next
16	    ccallf sqrt, {}, {2.0}      ; xmm0 = sqrt(2.0)
(gdb) info registers r12
r12            0x3                 3
```

At `main`, `rdi` is `argc` and `rsi` is `argv`. `next` steps over `ccall` lines, including the whole C function. Breakpoints on C functions work too: `break printf`, `break gtk_main`. Double values are in the SSE registers: after the `sqrt` call, `p $xmm0.v2_double[0]` prints `$1 = 1.4142135623730951`.

Callbacks you hand to C (GTK signal handlers, `qsort` comparators) are ordinary labels: `break on_click` stops when C calls them.

## nkgdb: gdb with nasmkit commands

`nkgdb` takes a program, an `.asm` file or a project directory (the last two are built with nkbuild first), and starts gdb with Intel syntax and the `nk-*` commands. `-b` sets breakpoints and runs to the first; a bare line number means a line of the `.asm` file you named, so the [[#Always name the file in a line breakpoint|file trap]] is gone:

```sh
nkgdb first.asm                 # build, then gdb (type: break first.asm:11, run)
nkgdb -b 11 first.asm           # stop at line 11 of first.asm
nkgdb -a -b 11 first.asm        # ... and after every stop show the line's
                                # instructions and the registers
nkgdb -r build/crash            # run at once (to see a crash)
nkgdb -t -b 11 first.asm        # in the TUI (what Lite XL's Shift+F9 runs)
nkgdb build/wc notes.txt        # with program arguments
```

The commands, all described in [[nkgdb]]:

| Command | What it does |
|---|---|
| `nk-regs` | registers and decoded flags, `*` on the ones changed since the last stop |
| `nk-macro` | the instructions the current line (a macro call) expanded to |
| `nk-next` | step over the current line, however many instructions the macro has |
| `nk-why` | after a crash: the bad address, the register it came from, the likely cause |
| `nk-str ADDR [LEN]`, `nk-mem ADDR [N]` | a string with escapes; a hex + ASCII dump |
| `nk-stack [N]` | the stack, with return addresses, frames, strings and heap blocks named |
| `nk-heap PTR`, `nk-heap-stats` | a heap block (live or freed, written after free?); the allocator's state |
| `nk-vec ADDR`, `nk-map ADDR` | a Vec's items; a Map's keys and values |

A crash, explained (the program is in [[nkgdb#The commands]]):

```text
$ nkgdb -r people.asm
...
Program received signal SIGSEGV, Segmentation fault.
0x0000000000401079 in show () at /home/you/asm/people.asm:31
31	    print_udec qword [rbx]
(gdb) nk-why
signal:      SIGSEGV, invalid memory access
where:       people.asm:31 in show+64   print_udec qword [rbx]
instruction: push   QWORD PTR [rbx]
memory:      reads [rbx] = 0x0 (8 bytes)
               rbx      = 0x0 (0)
cause:       address 0x0 is in the first page: a NULL pointer
             rbx = 0: the pointer was never set, or set from a failed call (0 = out of memory?)
```

The crash is inside the expansion of `print_udec`: `nk-macro` shows which of its instructions faulted:

```text
(gdb) nk-macro
people.asm:31:  print_udec qword [rbx]
   0x401077 <show+62>        push   0x1
=> 0x401079 <show+64>        push   QWORD PTR [rbx]
   0x40107b <show+66>        pop    rsi
   0x40107c <show+67>        pop    rdi
   0x40107d <show+68>        call   0x40193d <nk_fput_udec>
   5 instruction(s), 11 byte(s), 1 call(s)
```

Combined with `NK_HEAP_DEBUG=1` ([[#Memory bugs: NK_HEAP_DEBUG=1]]), `nk-why` names a use after free or a write past the end of a block, and `nk-heap` tells a live block from a freed one.

## edb

edb (`edb-debugger`) shows everything at once: the disassembly (CPU view), the registers (changed ones in red), the stack and a memory dump. It is good for watching what each instruction does. It works with machine code: it shows symbols (`_start`, `main`, your labels) but not your source lines.

Start it:

```sh
edb --run ./build/first              # load and run, stops at the first stop point
edb --run ./build/first arg1 arg2    # with arguments
edb --attach PID                     # attach to a running process
```

From Lite XL, F9 builds and runs `edb --run` on the current file. The `--stdin FILE` / `--stdout FILE` options (before `--run`) redirect the program's input and output.

Its usual keys (check edb's Debug menu if one does not match your version):

| Key | Action |
|---|---|
| F9 | run / continue |
| F7 | step into (one instruction) |
| F8 | step over (a `call` counts as one instruction) |
| Ctrl+F9 | run until return (Xfce uses Ctrl+F9 to switch workspaces: there, use edb's Debug menu instead) |
| F2 | toggle a breakpoint on the selected instruction |
| Ctrl+G | go to an address or symbol in the CPU view (type `_start` or a label) |

Working with nasmkit programs in edb:

- Macros appear as their expansions. `print_lit "Hi", 10` is `push 1 / push ADDR / push 3 / pop rdx / pop rsi / pop rdi / mov eax, 1 / syscall`: step over the `syscall` with F8.
- `call nk_fput_udec` and other library calls: F8 to step over.
- A `main` program starts in the C start-up code. Go to `main` with Ctrl+G, set a breakpoint with F2, continue with F9.
- To see a variable, right-click in the dump pane, choose "Goto Expression" and type the label.

### Breakpoints on source lines: nkaddr

edb takes addresses, not `file:line`. `tools/nkaddr` (installed next to `nkbuild`) reads the program's line table and gives the address of each line:

```text
$ nkaddr build/hello hello.asm:15 hello.asm:18
0x40102d  hello.asm:15  _start+45
0x40104a  hello.asm:18  _start+74  (no code on this line: the next instruction)
```

In edb press Ctrl+G, paste the address, then F2. From Lite XL this is automatic: F9 runs nkaddr on your F8 breakpoints, lists them in the log and copies the addresses to the clipboard (one per line). Command `nasmkit:copy-breakpoint-addresses` does the same without starting edb. nkaddr exits with status 1 if a line has no code after it, and 2 on a usage error.

The edb part of this note is based on `edb --help` and edb's usual behaviour; the GUI itself was not exercised when this note was written.

## See also
- [[nkgdb]]
- [[crash_report]]
- [[Debug Info and .nolist Macros]]
- [[Clobbered Registers]]
- [[Stack Alignment]]
- [[Program Entry - _start vs main]]
- [[Troubleshooting]]
- [[Lite XL Workflow]]
