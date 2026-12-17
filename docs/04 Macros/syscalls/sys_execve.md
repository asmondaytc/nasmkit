---
tags: [macro, layer/syscalls, syscall]
layer: "[[syscalls.inc]]"
---
# sys_execve

Replace the running program with another executable. The process keeps its PID and open descriptors, but its code, data and stack are replaced by the new program.

**Syscall:** number 59 (`SYS_execve`) · `man 2 execve` · `int execve(const char *pathname, char *const argv[], char *const envp[]);`

## Syntax
```nasm
sys_execve PATH, ARGV, ENVP
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATH` | NUL-terminated path of the program. **No `PATH` search**: give `/bin/echo`, not `echo` | label, register |
| `ARGV` | address of an array of pointers to NUL-terminated strings, **ended by a 0 qword**. `argv[0]` is by convention the program name | label, register |
| `ENVP` | address of a 0-terminated array of `"NAME=value"` string pointers, or of a single 0 qword for an empty environment | label, register |

## Result
- **On success it does not return.** The new program is running in this process.
- **It returns only on failure**, with `rax` = `-errno`: `-ENOENT` (2, no such file), `-EACCES` (13, not executable, or `noexec` mount), `-ENOEXEC` (8, not a recognised executable format), `-E2BIG` (7, arguments too long), `-EFAULT` (14, a bad pointer, often a missing 0 terminator), `-ENOMEM` (12), `-ETXTBSY` (26). See [[Error Handling]].

## Registers
- **Clobbers:** rax (result), rcx, r11, rdi, rsi, rdx (this matters only on failure: on success the program is gone)
- **Preserves:** everything else

## Example
Run `/bin/echo` with one argument, passing on our own environment:

```nasm
%include "io.inc"

section .rodata
path:  db "/bin/echo", 0
arg0:  db "echo", 0
arg1:  db "hello from execve", 0

section .data
argv:  dq arg0, arg1, 0         ; NULL-terminated array of pointers

section .text
global _start
_start:
    ; envp = &argv[argc + 1] on the initial stack: pass our environment on
    mov rax, [rsp]              ; argc
    lea rbx, [rsp + 8*rax + 16]
    sys_execve path, argv, rbx
    ; only reached if execve failed
    die "execve /bin/echo"
```
```text
hello from execve
```

## Notes
- **Anything after `sys_execve` is error handling.** The example uses [[die]] directly.
- **Both arrays must end with a 0 qword.** Without it the kernel reads past the end, usually failing with `-EFAULT` or passing garbage arguments.
- **Getting your own environment:** at `_start` the stack holds `argc`, then `argc` argv pointers, a 0, then the envp pointers. So `envp = rsp + 8*argc + 16`, computed before anything is pushed. See [[Program Entry - _start vs main]].
- **Usual pattern:** [[sys_fork]], then the child calls `sys_execve` and, if that fails, [[sys_exit]] with a non-zero status (127 is the shell's convention for "not found"); the parent calls [[sys_wait4]].
- Open descriptors stay open in the new program unless they have close-on-exec (`O_CLOEXEC`). Redirect with [[sys_dup2]] before calling execve.
- Scripts work if they start with `#!`: the kernel runs the interpreter named there.
- Memory mappings, the heap and signal handlers do not survive; ignored signals stay ignored.

## Under the hood
```nasm
    ; sys_execve path, argv, rbx  expands to:
    sys SYS_execve, path, argv, rbx
```

## See also
- [[sys_fork]], [[sys_wait4]], [[sys_wait]]
- [[sys_dup2]], [[sys_pipe]]: redirect the new program's input and output
- [[Recipe - Run Another Program]]
- [[Recipe - Process Command-Line Arguments]]
- [[Program Entry - _start vs main]]
