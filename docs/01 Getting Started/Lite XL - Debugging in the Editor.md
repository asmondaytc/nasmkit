---
tags: [getting-started, editor, debugging]
---
# Lite XL - Debugging in the Editor

Ctrl+F9 debugs the program you are editing without leaving Lite XL: it builds the program, starts it under gdb and stops at your F8 breakpoints. The current line gets a coloured bar in the editor, a panel at the right shows the registers, the flags, the top of the stack and `xmm0`-`xmm3`, and F10 steps one source line at a time, where a macro line counts as one line. When the program crashes, the crash line is marked and [[nkgdb#nk-why|nk-why]] explains the crash in the panel. The code is in `editor/lite-xl/nasmkit/debug.lua`, a feature file of the plugin ([[Lite XL Workflow]]).

Underneath it is gdb with the nasmkit commands of [[nkgdb]], driven through GDB/MI, gdb's interface for programs (`gdb --interpreter=mi3`). A thread reads gdb's answers, so the editor never waits for gdb: you can scroll, edit and switch files while the program runs.

## Keys and commands

| Key | Command | What it does |
|---|---|---|
| Ctrl+F9 | `nasmkit:debug-start` | save, build, start the program under gdb and run it to the first F8 breakpoint; with no breakpoint, stop at the first line of `main` (a C-library program) or `_start` |
| F10 | `nasmkit:debug-step-over` | run the current source line and stop at the next one. A macro line is one step, calls included ([[nkgdb#nk-macro and nk-next|nk-next]]) |
| Shift+F10 | `nasmkit:debug-step-into` | step into the proc of a `call` or `invoke` on the current line (gdb's `step`) |
| Ctrl+F10 | `nasmkit:debug-run-to-caret` | run until the program reaches the line with the caret (or an earlier breakpoint) |
| Shift+F5 | `nasmkit:debug-continue` | run to the next breakpoint, a crash or the end |
| Ctrl+F2 | `nasmkit:debug-stop` | kill the program and gdb |
| F8 | `nasmkit:toggle-breakpoint` | as always: set or remove a breakpoint. During a session it is also set or removed in gdb at once |

All of them are in the command palette (Ctrl+Shift+P, type `debug`). The five session commands appear only while a session runs. Outside a session F10 keeps its Lite XL meaning (toggle line wrapping). F11 stays Lite XL's full-screen key.

## What you see

**The current line.** The line where the program stopped has a blue bar across it and a solid mark at its left edge. Its file is opened and scrolled to when needed, also another file of a project or a library file you stepped into. The caret is not moved, so Ctrl+F10 still runs to where *you* put it. While the program runs, after Shift+F5 or Ctrl+F10, the bar is gone.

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

* = changed since the last stop
```

Each register is shown in hex and as a signed decimal. A `*` after a name, and a shaded line, mark a value that changed since the previous stop: here `rdi` got the argument and `rsp` moved down for the call. `rsp+0` is the return address into `_start`. The flags line names the flags that are set; below it are the four that conditional jumps test. Each xmm register is shown as two doubles (`movsd` uses the low one) and as two qwords in hex, low first: `6.0` shows as `6 | 0` and `4018000000000000 | 0000000000000000`.

**The output panel** ("nasmkit debug output", at the bottom) shows the command line and then the program's output as it comes. At the end it shows the exit status:

```text
$ /home/you/asm/build/prog
hello
done

[the program exited with code 3]
```

The session then ends by itself. The status bar shows `nasmkit: the program exited with code 3; debug session ended`.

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

The registers below it are those at the crash. Shift+F5 then lets the signal kill the program (`[the program was killed by SIGSEGV]`); Ctrl+F2 ends it at once. [[nkgdb#nk-why]] lists the causes nk-why recognises.

## Settings

In your `init.lua`:

```lua
config.plugins.nasmkit.run_args = "notes.txt -v"   -- the program's arguments (shell syntax)
config.plugins.nasmkit.gdb = "gdb"                 -- the gdb to use (a name or a path)
config.plugins.nasmkit.debug_line_color = { 70, 130, 210, 80 }  -- the bar: r, g, b, alpha
```

`run_args` is the same setting Ctrl+F5 uses (`nasmkit:set-run-arguments`). The program's standard input is `/dev/null`; to give it a file, end the arguments with a redirection: `run_args = "-v < input.txt"`.

## Limits

- The program cannot be typed into. Its stdin is `/dev/null` or a file (above), and its output goes through a file into the panel. A full-screen program (ncurses, `term_ansi.inc`) is better debugged with Shift+F9 ([[nkgdb]] in a terminal).
- Shift+F10 on a line that calls a library routine (most macros do) enters the routine in `lib/*.asm`, which has line information too. F10 there, or Shift+F5 to a breakpoint, brings you back. Stepping into a proc stops on its `proc` line first, where the frame is set up.
- Stepping in code without line information (inside the C library) shows `0x... in func (no source line ...)` in the panel instead of a line. Shift+F5 or a breakpoint gets you out.
- F10 uses nkgdb.py's `nk-next`, which needs a gdb with Python (Debian's has it). Without Python F10 uses gdb's `next`, and a crash shows no explanation.
- Your `~/.gdbinit` is not read: its output could confuse the panel. Breakpoints are file and line, as for Shift+F9. A line without code (a comment) stops at the next line that has code.
- Ctrl+F2, the end of the program, and closing Lite XL all end gdb and the program. Only the gdb and the program that Ctrl+F9 started are stopped.
- To see the conversation with gdb, start Lite XL with `NK_MI_TRACE=/tmp/mi.log`: every line sent to gdb (`>`) and received (`<`) is appended there.

## See also

- [[Lite XL Workflow]]: the other keys (F8 breakpoints, Shift+F9 gdb in a terminal, F9 edb)
- [[nkgdb]]: the gdb commands behind F10 and the crash explanation
- [[Debugging with edb and gdb]]
