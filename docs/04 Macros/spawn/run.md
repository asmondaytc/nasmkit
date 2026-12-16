---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# run

Run a program and wait for it to end: `rax` = its exit status, 128 + the signal if one killed it, or `-errno` if it could not be started. `PATH` is searched like the shell does; the environment is passed on.

## Syntax
```nasm
run ARGV
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `ARGV` | address of an array of string pointers ending with a 0 pointer; `ARGV[0]` is the program (searched in `PATH` if it has no `/`) | label (e.g. from [[def_argv]]), register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable).
- `rdx` = the child's pid (after it ran).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; run.asm - run programs and look at how they ended
%include "spawn.inc"
%include "fmt.inc"

def_argv a_echo,  "echo", "hello from echo"
def_argv a_false, "false"
def_argv a_exit,  "sh", "-c", "exit 42"
def_argv a_kill,  "sh", "-c", "kill -TERM $$"
def_argv a_none,  "no-such-program"

section .text
global _start
_start:
    run a_echo
    print "echo:            %d\n", rax
    run a_false
    print "false:           %d\n", rax
    run a_exit
    print "exit 42:         %d\n", rax
    run a_kill
    print "killed (TERM):   %d\n", rax
    run a_none
    print "no-such-program: %d\n", rax
    jerr .failed                    ; negative: it never ran
    sys_exit 0
.failed:
    eprint_lit "could not run it: "
    eprint_errno
    eprint_lit 10
    sys_exit 1
```
```text
hello from echo
echo:            0
false:           1
exit 42:         42
killed (TERM):   143
no-such-program: -2
```

## Notes
- **Test the sign first.** `jerr` / `or_die` / `.if rax < 0` catch "could not start"; 0 and up is how it ended. The shell would print `command not found` and set `$?` to 127; `run` gives `-ENOENT` instead, so you can tell "not found" from a program that exits with 127.
- **PATH search** follows `execvp`: each directory of the `PATH` variable of the environment the child gets is tried in order; an empty entry means the current directory; a candidate that exists but is not executable (`EACCES`) is skipped, and `-EACCES` is reported only if nothing else is found; with no `PATH` at all, `/usr/local/bin:/bin:/usr/bin` is used. A file without `#!` that the kernel cannot run is run with `/bin/sh`, as `execvp` does.
- **stdin, stdout, stderr are shared** with your program: the child writes to your terminal (or pipe or file). For capturing, use [[run_capture]]; for other descriptors, [[spawn_io]].
- **Open descriptors are inherited** unless they have `O_CLOEXEC` (the kernel's rule). Open files with `O_CLOEXEC` when a child should not get them. The descriptors `spawn.inc` makes itself are all `O_CLOEXEC`.
- `run` blocks until the program ends; signals arriving meanwhile do not interrupt it (`EINTR` is retried). To limit the time, use [[run_timeout]]; to do other work meanwhile, [[spawn]] + [[wait_pid]].

## Under the hood
```nasm
    push ARGV
    pop rdi
    call nk_run          ; nk_spawn_io(argv, -1, -1, -1), then nk_wait_pid(pid, -1)
```
[[nk_spawn_io]] starts the child with `clone(CLONE_VM | CLONE_VFORK)` (no copy of your memory; you sleep until it has called `execve`) and reports a failed `execve` through shared memory, so you get the real `errno`. [[nk_wait_pid]] calls `wait4` and turns the status word into 0–255 or 128 + signal. The details are in [[spawn.inc#How a program is started]].

## See also
- [[run_cmd]], [[run_shell]]: a command line as a string
- [[run_capture]], [[run_timeout]], [[spawn]]
- [[Recipe - Run Other Programs]]
- [[spawn.inc]]
