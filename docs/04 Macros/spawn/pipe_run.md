---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# pipe_run

Run two programs connected by a pipe, like the shell's `a | b`: the standard output of the first is the standard input of the second. `rax` = the status of the second, `rdx` = the status of the first.

## Syntax
```nasm
pipe_run ARGV1, ARGV2
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ARGV1` | the writer (left of the `|`) | label, register, `qword [mem]` |
| `ARGV2` | the reader (right of the `|`) | label, register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable) of `ARGV2`, `rdx` = the same for `ARGV1`.
- If `ARGV1` cannot be started: `rax` = its `-errno`. If `ARGV2` cannot be started: `rax` = its `-errno`; `ARGV1` was started and has been collected.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; pipe_run.asm - two programs connected like "a | b"
%include "spawn.inc"
%include "fmt.inc"

def_argv fruit, "printf", "cherry\napple\nbanana\n"
def_argv sort,  "sort"
def_argv yes,   "yes"
def_argv head1, "head", "-n", "1"

section .text
global _start
_start:
    pipe_run fruit, sort
    print "sort: %d, printf: %d\n", rax, rdx
    pipe_run yes, head1             ; yes is stopped by SIGPIPE (13)
    print "head: %d, yes: %d\n", rax, rdx
    sys_exit 0
```
```text
apple
banana
cherry
sort: 0, printf: 0
y
head: 0, yes: 141
```

## Notes
- `yes` never stops on its own: when `head` exits, the next write of `yes` hits a pipe with no reader and the kernel kills it with `SIGPIPE`, hence 128 + 13 = 141. The shell hides this; `pipe_run` shows it in `rdx`. A writer killed by `SIGPIPE` is usually fine.
- The reader's output and the writer's stderr go to your stdout/stderr. To capture the result of a pipeline, use [[run_capture]] on `["/bin/sh", "-c", "a | b"]`, or [[spawn_io]] with your own pipes.
- Longer pipelines: [[spawn_io]] with one `pipe2` between each pair (see [[Recipe - Run Other Programs#Variations]]).

## Under the hood
```nasm
    push ARGV1
    push ARGV2
    pop rsi
    pop rdi
    call nk_pipe_run
```
[[nk_pipe_run]] makes a `pipe2(O_CLOEXEC)`, starts `ARGV1` with the write end as stdout and `ARGV2` with the read end as stdin ([[nk_spawn_io]]), **closes both ends in your process** (otherwise the reader would never see end-of-file), and waits for the writer, then the reader.

## See also
- [[run_capture]], [[spawn_io]], [[run_shell]]
- [[spawn.inc]]
