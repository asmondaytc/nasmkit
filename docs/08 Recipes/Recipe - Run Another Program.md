---
tags: [recipe, layer/syscalls, process]
---
# Recipe - Run Another Program

**Goal:** start another program, wait for it to finish, and find out how it ended: its exit status, or the signal that killed it. This is what a shell does: `fork` + `execve` + `wait4`.

This recipe shows the system calls underneath. For everyday use, [[spawn.inc]] does all of it in one macro, with `PATH` search, output capture, pipes and time limits: see [[Recipe - Run Other Programs]].

## The program

`run` starts four programs one after the other: one that succeeds, one that exits with status 3, one that kills itself with `SIGTERM`, and one that does not exist.

```nasm
; run.asm - start other programs with fork + execve, wait, report the status
%include "io.inc"

section .rodata
cstr echo_path, "/bin/echo"
cstr echo_a1,   "hello from"
cstr echo_a2,   "a child process"
cstr sh_path,   "/bin/sh"
cstr sh_c,      "-c"
cstr sh_exit3,  "exit 3"
cstr sh_kill,   "kill -TERM $$"
cstr bad_path,  "/no/such/program"

section .data
; argv arrays: pointers to NUL-terminated strings, ending with a 0 pointer
argv_echo: dq echo_path, echo_a1, echo_a2, 0
argv_exit: dq sh_path, sh_c, sh_exit3, 0
argv_kill: dq sh_path, sh_c, sh_kill, 0
argv_bad:  dq bad_path, 0

section .bss
envp:    resq 1                 ; our own environment, passed on to children
wstatus: resd 1                 ; int filled in by wait4

section .text
global _start
_start:
    ; the stack holds argc, argv[0..argc-1], 0, envp[0..], 0
    mov rax, [rsp]                          ; argc
    lea rax, [rsp + 8*rax + 16]             ; skip argc, argv[], and its 0
    mov [envp], rax

    lea rdi, [argv_echo]
    call run
    lea rdi, [argv_exit]
    call run
    lea rdi, [argv_kill]
    call run
    lea rdi, [argv_bad]
    call run
    sys_exit 0

; -----------------------------------------------------------------------------
; run(argv) - run argv[0] with arguments argv, wait for it, print the result
; -----------------------------------------------------------------------------
run:
    push rbx
    push r12
    push r13                                ; (3 pushes: keeps the frame simple)
    mov rbx, rdi                            ; rbx = argv
    sys_fork                                ; rax = child pid (parent), 0 (child)
    or_die "fork"
    test rax, rax
    jz .child
    mov r12, rax                            ; r12 = child pid

    sys_wait4 r12, wstatus, 0, 0            ; block until that child ends
    or_die "wait4"
    print_lit "[pid "
    print_udec r12
    mov eax, [wstatus]
    and eax, 0x7f                           ; low 7 bits: signal number, 0 = exited
    jnz .signalled
    print_lit " exited with status "
    movzx eax, byte [wstatus + 1]           ; bits 8-15: exit status
    print_udec rax
    jmp .end
.signalled:
    mov r13, rax
    print_lit " killed by signal "
    print_udec r13
.end:
    print_lit "]", 10
    pop r13
    pop r12
    pop rbx
    ret

.child:
    sys_execve qword [rbx], rbx, qword [envp]   ; only returns on failure
    push rax
    eprint_lit "run: cannot execute "
    eprint_cstr qword [rbx]
    eprint_lit ": "
    pop rax
    eprint_errno
    eprint_lit 10
    sys_exit 127                            ; like the shell: 127 = not found
```

```sh
tools/nkbuild run.asm && build/run
```
```text
hello from a child process
[pid 826166 exited with status 0]
[pid 826167 exited with status 3]
[pid 826168 killed by signal 15]
run: cannot execute /no/such/program: No such file or directory
[pid 826169 exited with status 127]
```

The pids differ on every run.

## Step by step

### 1. argv arrays
`execve` takes the program's arguments as an array of pointers to NUL-terminated strings, ending with a 0 pointer. Build the strings with [[cstr]] and the array with `dq`:

```nasm
argv_echo: dq echo_path, echo_a1, echo_a2, 0
```

`argv[0]` is by convention the program's name or path. Each array element is one argument, exactly as given: there is no shell, so no quoting, globbing or `$VAR` expansion. When you need those, run `/bin/sh -c "command line"` as the program does for `exit 3`.

### 2. The environment
The third argument of `execve` is the environment, an array of `NAME=value` strings ending with 0. Passing the program's own environment on is the usual choice. In a `_start` program it starts right after `argv`'s 0 pointer, at `rsp + 8*argc + 16` ([[Recipe - Process Command-Line Arguments]]). In a `main` program it is `main`'s third argument (`rdx`), or the libc variable `environ`. Passing 0 (an empty environment) also works, but the child then has no `PATH`, `HOME` or `LANG`.

### 3. fork
[[sys_fork]] makes a copy of the process. It returns twice: in the parent `rax` = the child's pid, in the child `rax` = 0. A negative value means it failed (too many processes), caught by [[or_die]].

### 4. execve in the child
[[sys_execve]] `PATH, ARGV, ENVP` replaces the child's program with the new one. On success it never returns. If it returns, it failed: `rax` = `-errno`, for example `-ENOENT` (no such file) or `-EACCES` (not executable). The child must then exit; otherwise it would carry on running the parent's code. Exit status 127 is what shells use for "command not found".

`PATH` must be a path: `execve` does not search the `PATH` variable. `/bin/echo` works, `echo` does not.

### 5. wait4 in the parent
[[sys_wait4]] `PID, &wstatus, OPTIONS, &rusage` blocks until that child ends and stores a status word in the `int` at `wstatus`. `OPTIONS` = 0 means wait; `WNOHANG` means return 0 at once if it is still running. The last argument, a `struct rusage` pointer for CPU time statistics, can be 0. [[sys_wait]] `&wstatus` is the short form for "any child".

### 6. Decoding the status word

| Bits of `wstatus` | Meaning |
|---|---|
| 0-6 (`and eax, 0x7f`) | 0: the child exited normally; otherwise the number of the signal that killed it |
| 7 | 1 if a core dump was written |
| 8-15 (`byte [wstatus + 1]`) | the exit status, when bits 0-6 are 0 |

So `exit 3` gives `wstatus` = 0x0300 and `SIGTERM` (15) gives 0x000F. Signal numbers are in [[Process and Signal Constants]]. A shell reports a signal death as status 128 + signal (143 for `SIGTERM`).

## Running the command line you were given

The `argv` array on the stack is already in the format `execve` wants. `argv + 1` (`rsp + 16`) is an array that starts at the first argument and ends with the same 0, so a "run this" program needs no copying:

```nasm
; runcmd.asm - run a program given on the command line, report its exit status
;   runcmd /path/to/program [ARG]...
%include "io.inc"

section .bss
wstatus: resd 1

section .text
global _start
_start:
    mov r12, [rsp]                          ; argc
    cmp r12, 2
    jb .usage
    lea r13, [rsp + 16]                     ; &argv[1]: already a 0-terminated array
    lea r14, [rsp + 8*r12 + 16]             ; envp
    sys_fork
    or_die "fork"
    test rax, rax
    jnz .parent
    sys_execve qword [r13], r13, r14
    die "execve"                            ; rax = -errno; exits with status 1
.parent:
    sys_wait wstatus                        ; any child
    or_die "wait"
    print_lit "exit status: "
    movzx eax, byte [wstatus + 1]
    print_udec rax
    print_nl
    sys_exit 0
.usage:
    fail "usage: runcmd PROGRAM [ARG]..."
```
```text
$ build/runcmd /bin/sh -c 'echo child says hi; exit 7'
child says hi
exit status: 7
$ build/runcmd /bin/nonexist
execve: No such file or directory (errno 2)
exit status: 1
$ build/runcmd
usage: runcmd PROGRAM [ARG]...
```

Here the child reports a failed `execve` with [[die]], which exits with status 1.

## Variations

Each of these is one macro in [[spawn.inc]] ([[Recipe - Run Other Programs]]); here is how they work underneath.

- **Capture the output** ([[run_capture]]): create a pipe with [[sys_pipe]] `fds` (two `int`s: read end, write end). In the child, [[sys_dup2]] the write end onto `STDOUT` and close both ends, then `execve`. In the parent, close the write end and [[sys_read]] from the read end until 0, then wait.
- **Feed input** (`run_capture`'s `INPUT, INLEN`): the same with the pipe the other way round, onto `STDIN`. Write the input and read the output in one [[sys_poll]] loop, or a program with a lot of output dead-locks.
- **Redirect to a file** ([[spawn_io]]): in the child, [[sys_open]] the file and [[sys_dup2]] it onto `STDOUT` before `execve`.
- **Run in the background** ([[spawn]], [[wait_pid]], [[wait_any]]): do not wait at once; reap later with `sys_wait4 -1, wstatus, WNOHANG, 0` ([[Recipe - TCP Server]] reaps like this).
- **Stop a child** ([[kill_pid]], [[run_timeout]]): [[sys_kill]] `pid, SIGTERM`, then wait for it.
- **Time it:** read [[time_mono]] before `fork` and after `wait4` ([[Recipe - Measure Time and Sleep]]), or pass a `struct rusage` buffer (144 bytes; user CPU time `timeval` at offset 0, system time at 16) to `wait4`.
- **Search `PATH` yourself** (every [[spawn.inc]] macro does it): split the `PATH` value at `:` and try `execve` on `dir/name` for each directory until one does not fail with `-ENOENT`. In a `main` program, libc's `execvp` does it for you.

## See also
- [[sys_fork]], [[sys_execve]], [[sys_wait4]], [[sys_wait]]
- [[Recipe - Run Other Programs]] and [[spawn.inc]]: the same in one macro each
- [[Example - echo_server]]
- [[Process and Signal Constants]]
- [[Error Handling]]
