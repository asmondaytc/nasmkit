---
tags: [constants]
source: include/syscalls.inc
---
# Process and Signal Constants

Signal numbers for [[sys_kill]] and the `WNOHANG` option for [[sys_wait4]] (defined in [[syscalls.inc]]).

## Signals
| Name | Value | Default action | Typical use |
|---|---|---|---|
| `SIGHUP` | 1 | terminate | the terminal closed (window closed, SSH dropped) |
| `SIGINT` | 2 | terminate | what Ctrl-C sends |
| `SIGQUIT` | 3 | terminate with core dump | what `Ctrl-\` sends |
| `SIGKILL` | 9 | terminate; cannot be caught or ignored | last resort |
| `SIGTERM` | 15 | terminate | polite "please exit" (what `kill PID` sends) |
| `SIGCHLD` | 17 | ignore | sent to a parent when a child stops or exits |

`kill -l` lists every signal; other numbers can be passed as immediates: `sys_kill rbx, 10` sends `SIGUSR1`.

[[term_raw]] installs a handler for `SIGINT`, `SIGTERM`, `SIGHUP` and `SIGQUIT` that restores the terminal and then ends the program by the same signal; see [[term_raw#Automatic clean-up]].

## Wait options
| Name | Value | Meaning |
|---|---|---|
| `WNOHANG` | 1 | [[sys_wait4]] returns 0 at once if no child has changed state, instead of waiting |

## Decoding the wait status
[[sys_wait4]] and [[sys_wait]] store a 32-bit status word:
- **Exited normally** when `status & 0x7F` is 0. The exit code is `(status >> 8) & 0xFF`.
- **Killed by a signal** when `status & 0x7F` is not 0 (and not 0x7F). That value is the signal number.

## Example
```nasm
; k_proc.asm - fork a child, send it SIGTERM, read its status
%include "io.inc"

section .bss
status: resq 1
nap:    resq 2

section .text
global _start
_start:
    sys_fork
    or_die "fork"
    test rax, rax
    jz .child
    mov rbx, rax                    ; parent: rbx = child pid
    sys_wait4 rbx, status, WNOHANG, 0
    mov r12, rax                    ; 0 = child still running
    print_lit "wait4 with WNOHANG while the child runs: "
    print_sdec r12
    print_nl
    sys_kill rbx, SIGTERM
    sys_wait4 rbx, status, 0, 0     ; now block until it ends
    print_lit "child killed by signal "
    mov eax, [status]
    and eax, 0x7f                   ; low 7 bits = signal number
    print_udec rax
    print_nl
    sys_exit 0
.child:
    mov qword [nap], 10             ; sleep 10 s (SIGTERM ends it first)
    sys_nanosleep nap, 0
    sys_exit 0
```
```text
wait4 with WNOHANG while the child runs: 0
child killed by signal 15
```

## See also
- [[sys_fork]], [[sys_execve]], [[sys_wait4]], [[sys_kill]]
- [[Recipe - Run Another Program]]
- [[Errno Values]]: `ECHILD`, `EINTR`
