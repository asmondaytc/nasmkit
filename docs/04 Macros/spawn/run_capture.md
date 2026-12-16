---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# run_capture

Run a program and catch its standard output in your buffer. Optionally feed it input on its standard input. Never writes more than `SIZE` bytes; output beyond that is read and thrown away, so the program always finishes normally.

## Syntax
```nasm
run_capture ARGV, BUF, SIZE [, INPUT, INLEN]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ARGV` | address of an array of string pointers ending with a 0 pointer; `ARGV[0]` is the program (searched in `PATH` if it has no `/`) | label (e.g. from [[def_argv]]), register, `qword [mem]` |
| `BUF` | where the output goes | label, register, `qword [mem]` |
| `SIZE` | the buffer's size in bytes | immediate, register, `qword [mem]` |
| `INPUT` | optional: bytes to send to the program's stdin; 0 (default) = it reads your stdin | label, `"literal"`, register, `qword [mem]` |
| `INLEN` | optional: how many bytes of `INPUT` | immediate, register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable).
- `rdx` = bytes stored in `BUF` (at most `SIZE`). **No NUL is added**: print with `%S` (`buf, rdx`) or add the 0 yourself.
- `rcx` = bytes the program wrote in all. `rcx > rdx` means the output did not fit and the rest was dropped.
- `rdx` and `rcx` are 0 if it could not be started.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; run_capture.asm - a program's output into a buffer
%include "spawn.inc"
%include "fmt.inc"

def_argv uname, "uname", "-s"
def_argv upper, "tr", "a-z", "A-Z"
def_argv count, "seq", "-s", " ", "1", "1000"

section .bss
buf: resb 64

section .text
global _start
_start:
    run_capture uname, buf, 64
    print "status %d, %d bytes: %S", rax, rdx, buf, rdx
    run_capture upper, buf, 64, "feed me", 7    ; with input on its stdin
    print "status %d: %S\n", rax, buf, rdx
    run_capture count, buf, 10                  ; more output than room
    mov rbx, rdx
    print "kept %d of %d bytes: [%S]\n", rbx, rcx, buf, rbx
    sys_exit 0
```
```text
status 0, 6 bytes: Linux
status 0: FEED ME
kept 10 of 3893 bytes: [1 2 3 4 5 ]
```

## Notes
- **Only stdout is captured**; the program's stderr goes to yours. To catch both, run it through `sh -c "prog 2>&1"`.
- **Input and output at the same time.** Both pipes are served from one `poll` loop, so a program that writes a lot before it has read all its input (`cat`, `sort` on big data) cannot dead-lock with you. The tests push 1 MiB through `cat` both ways.
- **A program that does not read its input** (or stops early) is fine: the rest of `INPUT` is dropped. `SIGPIPE` is ignored only while feeding it and then restored, so your program is never killed by it.
- `INPUT` given with `INLEN` = 0 means "empty stdin" (the program sees end-of-file at once), unlike `INPUT` = 0, which lets it read your stdin. For a program that must not touch your terminal, pass any address and 0.
- **The end of output is end-of-file, not the program's exit.** If the program starts a background process that keeps its stdout open (`sh -c "server &"`), `run_capture` waits for that one too, as `$(...)` does in the shell.
- For output of unknown size, [[run_capture_alloc]] grows a heap block instead.

## Under the hood
```nasm
    push ARGV
    push BUF
    push SIZE
    push INPUT
    push INLEN
    pop r8
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    call nk_run_capture
```
[[nk_run_capture]] makes one or two `pipe2(O_CLOEXEC)` pipes, starts the program with [[nk_spawn_io]], closes the child's ends, sets the input pipe non-blocking, then loops on `poll` over the output pipe (`read` into `BUF`, or into a 4 KiB scratch area once `BUF` is full) and the input pipe (`write` the next piece of `INPUT`; close it when done or on `EPIPE`). When the output pipe reaches end-of-file and the input is done, it waits for the program.

## See also
- [[run_capture_alloc]], [[pipe_run]], [[spawn_io]]
- [[Recipe - Run Other Programs]]
- [[spawn.inc]]
