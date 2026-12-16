---
tags: [layer]
---
# spawn.inc

Run other programs from assembly: wait for them, capture their output, feed them input, connect two with a pipe, run several in the background with time limits. System calls only, no libc: it works in `_start` programs and in `main` programs.

```nasm
%include "spawn.inc"
def_argv ls_cmd, "ls", "-l", "/tmp"
    run ls_cmd                      ; rax = exit status
    run_cmd "grep -c 'model name' /proc/cpuinfo"
    run_capture ls_cmd, buf, 4096   ; rdx = bytes of output in buf
```

## When to use it
Whenever your program needs another program: calling `git`, `make`, `convert`, `ffmpeg`; a test runner; a build tool; a menu that launches things; a job runner ([[Example - par]]). The raw system calls are shown in [[Recipe - Run Another Program]]; this layer adds what is easy to get wrong there: `PATH` search, the real error when a program cannot be started, no descriptor leaks, no dead-locks when both feeding and reading, `SIGPIPE`, `EINTR`, time limits, and zombies.

## What it includes and needs
- Includes [[syscalls.inc]] and [[io.inc]] ([[or_die]], [[jerr]], [[print_lit]] ... come with it).
- Runtime: `lib/spawn.asm` in `libnasmkit.a`, linked automatically. It uses `heap.o` (for [[run_cmd]], [[cmd_split]], [[run_capture_alloc]]), `file.o` (to read `/proc/self/environ` when needed) and `args.o`.
- Linux 5.3 or later for the precise timeouts (`pidfd_open`); older kernels fall back to checking every few milliseconds.

## Macros
`ARGV` is always the address of an array of string pointers ending with a 0 pointer (what `execve` takes): make one with [[def_argv]], [[cmd_split]], or by hand.

| Macro | Does | Result |
|---|---|---|
| [[def_argv]] `NAME, "prog", "arg" ...` | an argv array in `.rodata` | (data) |
| [[run]] `ARGV` | run, wait | `rax` = status |
| [[run_cmd]] `"cmd 'a b' c"` | split with shell quoting, run (no shell) | `rax` = status |
| [[run_shell]] `"a \| b > f"` | `/bin/sh -c`, run | `rax` = status |
| [[run_timeout]] `ARGV, MS` | run, kill if it takes longer | `rax` = status or `-ETIMEDOUT` |
| [[pipe_run]] `ARGV1, ARGV2` | `a \| b` | `rax` = status of b, `rdx` = of a |
| [[run_capture]] `ARGV, BUF, SIZE [, IN, LEN]` | run, stdout into `BUF`, optional stdin data | `rax` = status, `rdx` = stored, `rcx` = total |
| [[run_capture_alloc]] `ARGV [, IN, LEN]` | the same into a growing heap block | `rax` = status, `rdx` = block, `rcx` = length |
| [[spawn]] `ARGV` | start in the background | `rax` = pid |
| [[spawn_io]] `ARGV, IN, OUT [, ERR]` | the same with your descriptors as 0, 1, 2 | `rax` = pid |
| [[wait_pid]] `PID [, MS]` | wait for one child (with a limit) | `rax` = status or `-ETIMEDOUT` |
| [[wait_any]] `[MS]` | wait for any child | `rax` = status, `rdx` = pid; `-ECHILD` |
| [[kill_pid]] `PID, SIG` | send a signal | 0 / `-errno` |
| [[cmd_split]] `STRING` | split a command line into an argv block | `rax` = argv, `rdx` = count |
| [[spawn_env]] `ENVP` | the environment for later children | |

## The status
Every macro that waits returns one number in `rax`:

| `rax` | Meaning | Shell's `$?` |
|---|---|---|
| 0–255 | the program exited with this status (0 = success) | the same |
| 128 + N | the program was killed by signal N: 130 `SIGINT`, 134 `SIGABRT`, 137 `SIGKILL`, 139 `SIGSEGV`, 141 `SIGPIPE`, 143 `SIGTERM` | the same |
| negative | `-errno`: it could not be started (`-ENOENT` not found, `-EACCES` not executable, `-E2BIG` arguments too long), or `-ETIMEDOUT`, `-ECHILD` | 127, 126 |

So one test separates "did not run" (`jerr`, `.if rax < 0`) from "ran and failed" (`rax` > 0). Unlike the shell, a missing program is never confused with a program that exits with 127.

## A complete program
Which of these tools are installed, and in which version? [[run_capture]] gets the first line of `TOOL --version`; a negative status means "not installed". The argv array is filled in at run time, one tool after the other.

```nasm
; tools.asm - which of these tools are installed, and which version?
%include "spawn.inc"
%include "fmt.inc"
%include "str.inc"

section .data
tools:  dq t_nasm, t_ld, t_make, t_gdb, t_nope, 0
argv:   dq 0, v_flag, 0                 ; argv[0] filled in for each tool
t_nasm: db "nasm", 0
t_ld:   db "ld", 0
t_make: db "make", 0
t_gdb:  db "gdb", 0
t_nope: db "frobnicate", 0
v_flag: db "--version", 0

section .bss
out:    resb 256

section .text
global _start
_start:
    lea rbx, [tools]
.next:
    mov r12, [rbx]                      ; tool name
    test r12, r12
    jz .done
    mov [argv], r12
    run_capture argv, out, 255, "", 0   ; empty stdin: it must not wait for us
    mov r13, rax                        ; status
    mov r14, rdx                        ; bytes captured
    .if r13 < 0
        print "%-12s not installed\n", r12
    .elseif r13 != 0
        print "%-12s --version failed with %d\n", r12, r13
    .else
        mov byte [out + r14], 0
        str_chr out, 10                 ; keep the first line
        .if rax
            mov byte [rax], 0
        .endif
        print "%-12s %s\n", r12, out
    .endif
    add rbx, 8
    jmp .next
.done:
    sys_exit 0
```
```text
nasm         NASM version 3.01
ld           GNU ld (GNU Binutils for Debian) 2.47.50.20261204
make         GNU Make 4.4.1
gdb          GNU gdb (Debian 18.1-3) 18.1
frobnicate   not installed
```

The empty input (`""`, 0) gives each tool an empty stdin, so none of them can sit waiting for keyboard input.

## How a program is started
[[nk_spawn_io]], behind every macro, does what glibc's `posix_spawn` does:

1. **Block all signals**, so none can be handled in the child while it still shares our memory.
2. **`clone(CLONE_VM | CLONE_VFORK | SIGCHLD)`**: the child runs in *our* memory, on our stack (below `rsp`), and we sleep until it has called `execve` (or exited). No page tables are copied, so starting a program costs the same with a 1 GiB heap as with a 1 KiB one.
3. In the child: every signal handler is reset to the default (ignored signals stay ignored, as POSIX says); the descriptors for stdin/stdout/stderr are put in place with `dup2`; the signal mask is restored; then `execve` is tried on each `PATH` candidate.
4. If no `execve` works, the child writes `-errno` into a variable **in our stack frame** (the memory is shared) and exits with 127. When we wake up we read it, collect the dead child and return the error. If it is 0, the child is running the new program.

**Why not plain `fork`?** `fork` copies the page tables of the whole process (and marks every page copy-on-write), then `execve` throws the copy away. Measured here, 1000 runs of `/bin/true`: 0.40 ms each with either method in a small program; with 1 GiB of memory in use, `fork` + `execve` takes 1.0 ms and `spawn.inc` still 0.40 ms. A huge process can also fail to `fork` when memory overcommit is strict. The price of `CLONE_VM` is care: the child must not return, must not call anything that changes shared state (no heap, no buffered output), and must not run our signal handlers. The child code in `lib/spawn.asm` is about 200 lines of plain system calls that respect this. If you write your own `fork` code instead, the classic way to learn the child's `execve` error is a `pipe2(O_CLOEXEC)`: the child writes `errno` into it if `execve` fails, and the parent reads 0 bytes (end-of-file, the pipe closed by the successful `exec`) or 4.

**No descriptor leaks.** Every descriptor the layer makes (pipes, pidfds) is `O_CLOEXEC`, so a child gets only its 0, 1 and 2 from us. Descriptors **you** open are inherited unless you open them with `O_CLOEXEC` too; that is the kernel's rule. The test suite lists `/proc/self/fd` inside children to check this.

**`EINTR`, `SIGPIPE`, zombies.** Waiting, reading and writing retry after an interrupting signal. While feeding input, `SIGPIPE` is ignored (so a program that stops reading gives `EPIPE`, not a dead parent), and the previous action is restored afterwards. Every macro that waits collects its children; only [[spawn]] / [[spawn_io]] leave that to you.

## The environment
Children get your environment unless you choose another with [[spawn_env]]. Which array is "yours":

1. the one set with [[spawn_env]], if any;
2. otherwise `nk_envp`, if [[args_init]] or [[args_init_main]] ran: the array the kernel gave the program, no copying;
3. otherwise the environment read once from `/proc/self/environ` into a heap block. That file holds exactly the environment the program was started with, so `spawn.inc` also works in a program that never called [[args_init]], or in a library.

The original `envp` cannot be found later without [[args_init]] (by the time a macro runs, the stack has moved), which is why `/proc` is the fallback. In a libc program, `setenv`/`putenv` change libc's `environ`, which none of these sources see: pass `environ` with [[spawn_env]] if you change variables that way.

## Pitfalls
- **`run`, `spawn`, `pipe_run` ... are macro names.** After `%include "spawn.inc"`, a label or `proc` called `run` or `spawn` no longer assembles (`error: symbol 'run' not defined` and a warning that macro `run` takes 1 parameter). Rename the label.
- **`ARGV` is an array, not a string.** `run "ls -l"` passes the text's address as if it were an array: use [[run_cmd]] for a string.
- **NASM `"..."` strings have no escapes.** `"a\nb"` is a backslash and an `n`. Use backquotes (`` `a\nb` ``) or `10` bytes. (`printf "%s\n"` works because `printf` itself understands `\n`.)
- **Shell syntax needs a shell.** [[run]] and [[run_cmd]] do not expand `*.c`, `~`, `$HOME`, or handle `|` `>` `&&`. That is a feature (safe with odd file names); for the rest use [[run_shell]], and never put untrusted text in its string.
- **[[spawn]] without [[wait_pid]] leaves zombies.** Collect every background child.
- **A grandchild can keep a pipe open.** [[run_capture]] reads until end-of-file; a background process started by the program (`sh -c "daemon &"`) that inherits the pipe keeps it open. Redirect its output (`daemon >/dev/null &`).
- **[[run_timeout]] and [[kill_pid]] reach only the one process,** not the programs it started.
- **Not for threads or signal handlers.** These routines are not thread-safe (most of the library is: see [[thread.inc]]), and must not be called from a signal handler.

## See also
- [[Recipe - Run Other Programs]], [[Recipe - Run Another Program]] (the raw system calls)
- [[Example - par]]
- [[args.inc]], [[heap.inc]], [[Process and Signal Constants]]
- [[libnasmkit Routines#lib/spawn.asm]]
