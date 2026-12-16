---
tags: [macro, layer/spawn]
layer: "[[spawn.inc]]"
---
# run_shell

Run a command with `/bin/sh -c`, so pipes, redirections, `$VARS`, globs, `&&` and `;` all work: `rax` = the shell's exit status.

## Syntax
```nasm
run_shell STRING
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STRING` | the shell command, NUL-terminated | `"string literal"`, label, register, `qword [mem]` |

## Result
- `rax` = `STATUS`: 0–255 = the program's exit status; 128 + N = it was killed by signal N (like the shell's `$?`: 143 = `SIGTERM`, 137 = `SIGKILL`, 139 = `SIGSEGV`); negative = `-errno`, it could not be started (`-ENOENT` not found, `-EACCES` not executable). The status is the shell's: that of the last command of a pipeline, 127 when a command is not found, 126 when it is not executable.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; run_shell.asm - let /bin/sh do pipes, variables and redirections
%include "spawn.inc"
%include "fmt.inc"

section .text
global _start
_start:
    run_shell "printf 'pear\napple\nfig\n' | sort | head -n 2"
    print "status %d\n", rax
    run_shell "x=5; echo $((x * 8 + 2))"
    run_shell "exit 3"
    print "exit 3 -> %d\n", rax
    run_shell "no-such-command 2>/dev/null"
    print "not found -> %d\n", rax
    sys_exit 0
```
```text
apple
fig
status 0
42
exit 3 -> 3
not found -> 127
```

## Notes
- **Never paste untrusted text into the string.** A file name such as `x; rm -rf ~` is a second command to the shell. Use an argv array ([[run]]), [[run_cmd]], or [[pipe_run]] instead when any part comes from outside.
- `/bin/sh` is Debian's `dash`: POSIX shell syntax, not bash's extras (`[[ ]]`, arrays, `{1..5}`). For bash, run `"bash", "-c", "..."` with [[run]].
- Exactly `["/bin/sh", "-c", STRING, 0]` is run, with your environment (or [[spawn_env]]'s).
- Like any shell, it gives a command not found as status 127, not as `-ENOENT`: only a missing `/bin/sh` gives a negative result.

## Under the hood
```nasm
    push STRING
    pop rdi
    call nk_run_shell    ; builds ["/bin/sh", "-c", STRING, 0] on the stack, calls nk_run
```

## See also
- [[run]], [[run_cmd]], [[pipe_run]]
- [[spawn.inc]]
