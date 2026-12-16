---
tags: [recipe, layer/spawn, process]
---
# Recipe - Run Other Programs

**Goal:** use other programs from an assembly program the easy way: run one and check its status, capture its output, give it input, run a command line, use the shell when you need shell syntax, and stop a program that takes too long. All with [[spawn.inc]]; no libc. (To see the system calls underneath, read [[Recipe - Run Another Program]].)

## The program

```nasm
; tasks.asm - the everyday ways of running other programs
%include "spawn.inc"
%include "fmt.inc"

def_argv a_uname,  "uname", "-sm"
def_argv a_sort,   "sort", "-u"
def_argv a_wc,     "wc", "-l"
def_argv a_grep,   "grep", "-c", "^root:", "/etc/passwd"
def_argv a_slow,   "sh", "-c", "sleep 3; echo too late"

section .rodata
words:     db "pear", 10, "apple", 10, "pear", 10, "fig", 10, "apple", 10
words_len  equ $ - words

section .bss
buf: resb 4096

section .text
global _start
_start:
    ; 1. run it and check how it ended
    run a_grep                          ; grep prints the count itself
    or_die "grep"                       ; negative: it could not start
    print "grep status: %d (0 = found)\n", rax

    ; 2. capture its output
    run_capture a_uname, buf, 4096
    print "this machine: %S", buf, rdx

    ; 3. give it input and capture the output
    run_capture a_sort, buf, 4096, words, words_len
    print "sorted, without duplicates:\n%S", buf, rdx

    ; 4. a command line as a string; quoting works, no shell involved
    run_cmd "printf '%s\n' 'two words' and\ more"

    ; 5. only shell syntax needs the shell
    run_shell "ls /etc | grep -c conf"

    ; 6. a time limit
    run_timeout a_slow, 500
    .if rax == -ETIMEDOUT
        print_lit "the slow one was stopped after 0.5 s", 10
    .endif
    sys_exit 0
```
```text
1
grep status: 0 (0 = found)
this machine: Linux x86_64
sorted, without duplicates:
apple
fig
pear
two words
and more
42
the slow one was stopped after 0.5 s
```

The `1` comes from `grep -c` itself (its stdout is ours); `42` is the number of names in `/etc` containing `conf` on this machine.

## Step by step

### 1. Run and check: `run`
[[def_argv]] makes the argument array: `"grep", "-c", "^root:", "/etc/passwd"` is exactly what `grep` receives, one string per argument, no quoting needed. [[run]] starts the program (finding `grep` in `PATH`), waits, and returns the status in `rax`:

- **negative**: it could not be started at all. `or_die` (or `jerr`) catches this and prints, for example, `grep: No such file or directory (errno 2)`.
- **0 to 255**: its exit status. By convention 0 means success; `grep` returns 1 for "not found" and 2 for errors.
- **128 + N**: killed by signal N (143 = `SIGTERM`, 139 = `SIGSEGV`).

### 2. Capture the output: `run_capture`
[[run_capture]] `ARGV, BUF, SIZE` collects what the program writes to its stdout into `BUF`: `rdx` = bytes stored, never more than `SIZE`. No 0 byte is added, so print it with `%S` and the length. Output that does not fit is read and dropped (`rcx` = how much there was in all), so a talkative program cannot block or overflow anything. For output of any length, [[run_capture_alloc]] returns a heap block instead.

### 3. Give it input
Two more arguments, an address and a length, become the program's stdin. Here `sort -u` gets five lines. Feeding and reading happen in one loop, so even megabytes in and out cannot dead-lock (a classic bug when you write all the input first and only then read: the program blocks writing its output into a full pipe while you block writing its input into another).

### 4. A command line as a string: `run_cmd`
[[run_cmd]] splits a string into words like the shell does: blanks separate, `'...'` and `"..."` group, `\ ` escapes. Then it runs the words like [[run]]. Nothing else is interpreted, so it is safe even when a word contains `;` or `$`.

### 5. Shell syntax: `run_shell`
Pipes, redirections, globs and variables are shell features. [[run_shell]] runs `/bin/sh -c "..."`, so all of them work; `rax` is the shell's status. Do not build its string from text you did not write yourself (a file name like `x; rm -rf ~` would be a second command).

### 6. A time limit: `run_timeout`
[[run_timeout]] `ARGV, MS` kills the program (`SIGKILL`) if it has not finished after `MS` milliseconds, collects it, and returns `-ETIMEDOUT`. The wait wakes up the moment the program ends; it does not poll.

## A longer pipeline
[[pipe_run]] connects two programs. For three or more, make the pipes yourself with `pipe2` and hand their ends to [[spawn_io]] `ARGV, IN, OUT`, which starts a program in the background with those descriptors as its stdin and stdout:

```nasm
; pipeline.asm - three programs in a row: printf | sort | uniq -c
%include "spawn.inc"
%include "fmt.inc"

def_argv a_words, "printf", "b\na\nc\na\nb\na\n"
def_argv a_sort,  "sort"
def_argv a_uniq,  "uniq", "-c"

section .bss
p1:   resd 2                    ; int fds[2]: read end, write end
p2:   resd 2
pids: resq 3

section .text
global _start
_start:
    sys_pipe2 p1, O_CLOEXEC     ; printf -> sort
    or_die "pipe2"
    sys_pipe2 p2, O_CLOEXEC     ; sort -> uniq
    or_die "pipe2"
    movsxd rbx, dword [p1 + 4]
    spawn_io a_words, -1, rbx   ; stdout: p1's write end
    or_die "printf"
    mov [pids], rax
    movsxd rbx, dword [p1]
    movsxd r12, dword [p2 + 4]
    spawn_io a_sort, rbx, r12   ; stdin: p1, stdout: p2
    or_die "sort"
    mov [pids + 8], rax
    movsxd rbx, dword [p2]
    spawn_io a_uniq, rbx, -1    ; stdin: p2, stdout: ours
    or_die "uniq"
    mov [pids + 16], rax
    movsxd rdi, dword [p1]      ; close all our pipe ends, or sort and
    sys_close rdi               ; uniq would wait for ever for more input
    movsxd rdi, dword [p1 + 4]
    sys_close rdi
    movsxd rdi, dword [p2]
    sys_close rdi
    movsxd rdi, dword [p2 + 4]
    sys_close rdi
    xor ebx, ebx
.wait:
    wait_pid qword [pids + rbx*8]
    mov [pids + rbx*8], rax     ; keep the status in place of the pid
    inc ebx
    cmp ebx, 3
    jb .wait
    print "statuses: %d %d %d\n", qword [pids], qword [pids + 8], qword [pids + 16]
    sys_exit 0
```
```text
      3 a
      2 b
      1 c
statuses: 0 0 0
```

The one rule: **close your copies of every pipe end** after starting the programs. `sort` reads until end-of-file, and a pipe reaches end-of-file only when all its write ends are closed: if we kept `p1`'s write end open, `sort` would wait for ever. `O_CLOEXEC` on the pipes makes sure no child gets ends it should not have (`spawn_io` turns the flag off only on the copies it installs as 0, 1 and 2).

## Variations

- **Output to a file:** open it with `O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC` and pass it as `OUT` of [[spawn_io]]; close your copy, then [[wait_pid]]. Example in [[spawn_io]].
- **Capture stderr too:** `run_capture` on `"sh", "-c", "make 2>&1"`, or [[spawn_io]] with the same descriptor for `OUT` and `ERR`.
- **No input at all:** `run_capture ARGV, BUF, SIZE, "", 0` gives the program an empty stdin, so it cannot wait for your keyboard.
- **Several at once:** [[spawn]] each, then [[wait_any]] in a loop until it returns `-ECHILD`; [[Example - par]] keeps N jobs running.
- **A polite stop:** [[wait_pid]] `pid, MS`; on `-ETIMEDOUT` send [[kill_pid]] `pid, SIGTERM`, wait a little more, then `SIGKILL`.
- **Another environment:** [[spawn_env]] with your own `NAME=value` array; `0` goes back to yours.
- **Arguments known only at run time:** fill an array in `.bss` (`dq` slots, the last one 0) with string pointers, as the program in [[spawn.inc#A complete program]] does, or split a string with [[cmd_split]].

## See also
- [[spawn.inc]], [[run]], [[run_capture]], [[spawn_io]]
- [[Recipe - Run Another Program]]: `fork`, `execve`, `wait4` by hand
- [[Example - par]]
