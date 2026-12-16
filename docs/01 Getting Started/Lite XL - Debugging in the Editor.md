---
tags: [getting-started, editor, debugging]
---
# Lite XL - Debugging in the Editor

Ctrl+Shift+F9 debugs the program you are editing without leaving Lite XL: it builds the program, starts it under gdb and stops at your F8 breakpoints. The current line gets a coloured bar in the editor, a panel at the right shows the registers, the flags, the top of the stack, `xmm0`-`xmm3` and the call stack, and F10 steps one source line at a time, where a macro line counts as one line. A program caught in an endless loop can be paused where it is, a breakpoint can have a condition (`rcx == 3`), and a memory panel shows 256 bytes at any address. When the program crashes, the crash line is marked and [[nkgdb#nk-why|nk-why]] explains the crash in the panel. The code is in `editor/lite-xl/nasmkit/debug.lua`, a feature file of the plugin ([[Lite XL Workflow]]).

Underneath it is gdb with the nasmkit commands of [[nkgdb]], driven through GDB/MI, gdb's interface for programs (`gdb --interpreter=mi3`). A thread reads gdb's answers, so the editor never waits for gdb: you can scroll, edit and switch files while the program runs.

## Keys and commands

| Key | Command | What it does |
|---|---|---|
| Ctrl+Shift+F9 | `nasmkit:debug-start` | save, build, start the program under gdb and run it to the first F8 breakpoint; with no breakpoint, stop at the first line of `main` (a C-library program) or `_start` |
| Ctrl+Shift+F9 | `nasmkit:debug-pause` | while the program runs (after F5): stop it where it is ([[#Pause]]) |
| F10 | `nasmkit:debug-step-over` | run the current source line and stop at the next one. A macro line is one step, calls included ([[nkgdb#nk-macro and nk-next|nk-next]]) |
| Shift+F10 | `nasmkit:debug-step-into` | step into the proc of a `call` or `invoke` on the current line (gdb's `step`) |
| Ctrl+Shift+F10 | `nasmkit:debug-run-to-caret` | run until the program reaches the line with the caret (or an earlier breakpoint) |
| F5 | `nasmkit:debug-continue` | run to the next breakpoint, a crash or the end |
| Shift+F5 | `nasmkit:debug-stop` | kill the program and gdb |
| (palette) | `nasmkit:debug-step-out` | run to the end of the current routine and stop in its caller (gdb's `finish`) |
| (palette) | `nasmkit:debug-memory` | show 256 bytes at an address in the panel "nasmkit memory" ([[#The memory view]]) |
| (palette) | `nasmkit:debug-memory-qwords` | switch the memory panel between bytes + ASCII and qwords |
| (palette) | `nasmkit:debug-breakpoint-condition` | give the breakpoint on the caret line a condition; it gets an F8 breakpoint first if it has none ([[#Conditional breakpoints]]) |
| F8 | `nasmkit:toggle-breakpoint` | as always: set or remove a breakpoint. During a session it is also set or removed in gdb at once |

All of them are in the command palette (Ctrl+Shift+P, type `debug`). The session commands appear only while a session runs, and the pause command only while the program runs.

The keys avoid Ctrl+F1 to Ctrl+F12, which Xfce takes for its workspaces. F5, Shift+F5 and F10 have their debugger meaning only during a session: outside one, F5 runs the program in a terminal, Shift+F5 runs it in the output panel, and F10 keeps its Lite XL meaning (toggle line wrapping). F11 stays Lite XL's full-screen key.

## What you see

**The current line.** The line where the program stopped has a blue bar across it and a solid mark at its left edge. Its file is opened and scrolled to when needed, also another file of a project or a library file you stepped into. The caret is not moved, so Ctrl+Shift+F10 still runs to where *you* put it. While the program runs, after F5 or Ctrl+Shift+F10, the bar is gone.

**The registers panel** ("nasmkit registers", at the right; drag its edge to resize). This is the panel stopped inside `twice`, entered with Shift+F10 from an `invoke twice, rbx` line:

```text
stopped at prog.asm:8
rip  0x0000000000401000  twice
rax* 0x0000000000000000                    0
rbx  0x0000000000000015                   21
rcx  0x000000000040102f              4198447
rdx  0x0000000000000006                    6
rsi  0x0000000000402000              4202496
rdi* 0x0000000000000015                   21
rbp  0x0000000000000000                    0
rsp* 0x00007fffffffdbb8      140737488346040
r8   0x0000000000000000                    0
...
r15  0x0000000000000000                    0
flags* 0x246  PF ZF IF
       CF=0 ZF=1 SF=0 OF=0
-- stack  (rsp = 0x00007fffffffdbb8)
rsp+0*  0x0000000000401040
rsp+8*  0x00007fffffffdbd0
...
rsp+56* 0x00007fffffffe0c3
-- xmm0-xmm3  (2 doubles, low | high; hex)
xmm0  0 | 0
      0000000000000000 | 0000000000000000
...
-- call stack  (double-click: show the line)
#0  twice          prog.asm:8
#1  _start         prog.asm:17

* = changed since the last stop
```

Each register is shown in hex and as a signed decimal. A `*` after a name, and a shaded line, mark a value that changed since the previous stop: here `rdi` got the argument and `rsp` moved down for the call. `rsp+0` is the return address into `_start`. The flags line names the flags that are set; below it are the four that conditional jumps test. Each xmm register is shown as two doubles (`movsd` uses the low one) and as two qwords in hex, low first: `6.0` shows as `6 | 0` and `4018000000000000 | 0000000000000000`.

The call stack lists the routines the program is in, innermost first, each with the line it is at: `twice` at its `proc` line, called from line 17 of `_start` (the `invoke` line). Double-click a frame (or put the caret on it and press Enter) to open its file at that line. A `proc` has a proper frame; in plain code gdb shows what it can work out, sometimes only `_start`. The registers are always those of the innermost frame.

**The output panel** ("nasmkit debug output", at the bottom) shows the command line and then the program's output as it comes. At the end it shows the exit status:

```text
$ /home/you/asm/build/prog
hello
done

[the program exited with code 3]
```

The session then ends by itself. The status bar shows `nasmkit: the program exited with code 3; debug session ended`.

## Pause

A program in an endless loop never reaches a breakpoint. While it runs (after F5), press Ctrl+Shift+F9 or run `nasmkit:debug-pause`: gdb interrupts it, the line it was at gets the bar and the panel shows the registers, with `(paused)` after the place:

```text
stopped at loop.asm:11  (paused)
rip  0x0000000000401005  _start
...
```

From there everything works as after a breakpoint: F10 and Shift+F10 step, F5 runs on (and Ctrl+Shift+F9 pauses again), Shift+F5 ends the session.

When the program was in library code or waiting in a system call (a sleep, a read from a pipe), the place is that code, and a line under it says so:

```text
stopped at time.asm:64  (paused)
in a system call (waiting in the kernel), in library code (lib/time.asm, nk_sleep_ms): Step out (nasmkit:debug-step-out) returns to the caller, F5 continues
```

`nasmkit:debug-step-out` then runs to the end of the routine and stops on the line that called it in your program.

## The memory view

`nasmkit:debug-memory` asks for an address and shows the 256 bytes there in the panel "nasmkit memory", read again at every stop. Write the address the way NASM would:

| You type | It shows the memory at |
|---|---|
| `rsp`, `rbx` | the address in the register |
| `msg` | the label `msg` (a label is its address, as in NASM) |
| `[rbx+8]`, `msg+16` | the address `rbx+8`, `msg+16` (the outer brackets only group) |
| `qword [x]` | the label `x`, shown as qwords (`byte`/`word`/`dword` show bytes) |
| `0x402000`, `402000h` | that address |

Inside the outer brackets a second pair reads memory: `[[rbx]]` shows the memory at the pointer stored at `rbx`. This is a data label `greeting: db "Hi there!", 0, 1, 2, 255` followed by `counter: dq 0x1122334455667788`:

```text
memory at greeting = 0x40300c  (256 bytes, bytes; * = changed since the last stop)
0x000000000040300c  48 69 20 74 68 65 72 65  21 00 01 02 ff 88 77 66  Hi there!.....wf
0x000000000040301c  55 44 33 22 11 2c 00 00  00 02 00 00 00 00 00 08  UD3".,..........
...
```

Each row is the address, 16 bytes in hex and the same bytes as text (a dot for anything that is not printable ASCII). `nasmkit:debug-memory-qwords` switches to qwords, two per row, as gdb's `x/32gx` would show them; `qword [counter]` starts in that view:

```text
memory at qword [counter] = 0x403019  (256 bytes, qwords; * = changed since the last stop)
0x0000000000403019  0x1122334455667788  0x000000020000002c
...
```

A row whose bytes changed since the last stop ends with `*`. An address that cannot be read shows `memory at x: cannot read it (...)`. The address stays for the next session; run the command again to show another one.

## Conditional breakpoints

`nasmkit:debug-breakpoint-condition` asks for a condition for the breakpoint on the caret line (with no breakpoint there, it sets one first). The program then stops there only when the condition is true. Write it as gdb does; register names may leave out the `$`, and `[...]` reads memory as in NASM:

```text
rcx == 3
$rax > 100
qword [count] >= 10
byte [rsi] == 0
```

A conditional breakpoint has a small yellow square inside its red mark, and the registers panel lists them, after the call stack:

```text
-- conditional breakpoints
cond.asm:11  if rcx == 3
```

Running the command again shows the condition to change; an empty answer removes the condition and keeps the breakpoint. F8 on the line removes both. The conditions move with their lines while you edit, like the breakpoints. A condition gdb cannot work out (a misspelt label) is reported in the log (`the condition ...: No symbol "cuont" in current context.; it stops every time`), and the breakpoint then stops every time.

## A crash

When the program gets a signal (SIGSEGV, SIGFPE, ...) it stops at the faulting line, which is marked as usual. The status bar shows `nasmkit: the program crashed (SIGSEGV) at crash.asm:12`, and nk-why's explanation goes to the top of the registers panel and into the output panel:

```text
CRASH: SIGSEGV at crash.asm:12
signal:      SIGSEGV, invalid memory access
where:       crash.asm:12 in _start+31   mov rax, [rbx]
instruction: mov    rax,QWORD PTR [rbx]
memory:      reads [rbx] = 0x0 (8 bytes)
               rbx      = 0x0 (0)
cause:       address 0x0 is in the first page: a NULL pointer
             rbx = 0: the pointer was never set, or set from a failed call (0 = out of memory?)
```

The registers below it are those at the crash. F5 then lets the signal kill the program (`[the program was killed by SIGSEGV]`); Shift+F5 ends it at once. [[nkgdb#nk-why]] lists the causes nk-why recognises.

## Settings

In your `init.lua`:

```lua
config.plugins.nasmkit.run_args = "notes.txt -v"   -- the program's arguments (shell syntax)
config.plugins.nasmkit.gdb = "gdb"                 -- the gdb to use (a name or a path)
config.plugins.nasmkit.debug_line_color = { 70, 130, 210, 80 }  -- the bar: r, g, b, alpha
config.plugins.nasmkit.debug_condition_color = { 240, 200, 60, 255 }  -- a condition's mark
```

`run_args` is the same setting the run keys use (`nasmkit:set-run-arguments`). The program's standard input is `/dev/null`; to give it a file, end the arguments with a redirection: `run_args = "-v < input.txt"`.

## Limits

- The program cannot be typed into. Its stdin is `/dev/null` or a file (above), and its output goes through a file into the panel. A full-screen program (ncurses, `term_ansi.inc`) is better debugged with Shift+F9 ([[nkgdb]] in a terminal).
- Shift+F10 on a line that calls a library routine (most macros do) enters the routine in `lib/*.asm`, which has line information too. F10 there, `nasmkit:debug-step-out`, or F5 to a breakpoint, brings you back. Stepping into a proc stops on its `proc` line first, where the frame is set up.
- Stepping in code without line information (inside the C library) shows `0x... in func (no source line ...)` in the panel instead of a line. F5 or a breakpoint gets you out.
- F10 uses nkgdb.py's `nk-next`, which needs a gdb with Python (Debian's has it). Without Python F10 uses gdb's `next`, and a crash shows no explanation.
- Your `~/.gdbinit` is not read: its output could confuse the panel. Breakpoints are file and line, as for Shift+F9. A line without code (a comment) stops at the next line that has code.
- Shift+F5, the end of the program, and closing Lite XL all end gdb and the program. Only the gdb and the program that Ctrl+Shift+F9 started are stopped.
- Breakpoints follow your edits, and gdb gets the new lines before the program runs on. But the program is the one built at the start: after editing, its code no longer matches the lines, so rebuild (Ctrl+Shift+F9 again) before trusting new breakpoints.
- Conditions are kept while Lite XL runs, not between sessions of the editor.
- Pause interrupts the program with gdb (`-exec-interrupt`); the SIGINT is not passed on to the program.
- To see the conversation with gdb, start Lite XL with `NK_MI_TRACE=/tmp/mi.log`: every line sent to gdb (`>`) and received (`<`) is appended there.

## See also

- [[Lite XL Workflow]]: the other keys (F8 breakpoints, Shift+F9 gdb in a terminal, F9 edb)
- [[nkgdb]]: the gdb commands behind F10 and the crash explanation
- [[Debugging with edb and gdb]]
