---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# quit

End the program with an exit status, after running nasmkit's clean-up: if [[term_raw]] is active, the terminal is restored first. Use it instead of [[sys_exit]] in any program that changes the terminal. Never returns.

## Syntax
```nasm
quit STATUS
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STATUS` | exit status, 0–255 (0 = success) | register, immediate, `qword [mem]` |

## Result
- If [[term_raw]] has been called at any point, [[term_cleanup]] runs (after [[curses_start]], `endwin` runs instead): the original input mode comes back (if still raw), colors are reset, the cursor is shown if [[term_hide_cursor]] hid it, and the main screen returns if [[term_alt_screen]] was used.
- The process ends with `exit_group(STATUS)`: all threads end. The shell sees `STATUS & 255`.
- Never returns.

## Registers
Does not return, so nothing is preserved.

## Example
```nasm
; count down, quit early with status 3 if an argument is given
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    mov r12, [rsp]              ; argc
    print_lit "starting", 10
    cmp r12, 1
    je .normal
    print_lit "argument given: stopping with status 3", 10
    quit 3
.normal:
    print_lit "no arguments: status 0", 10
    quit 0
```
```text
$ ./build/quit
starting
no arguments: status 0
$ echo $?
0
$ ./build/quit x
starting
argument given: stopping with status 3
$ echo $?
3
```

## Notes
- **`quit` or `sys_exit`?** [[sys_exit]] is the raw system call: it ends the process immediately and runs nothing. `quit` first calls the clean-up hook `nk_exit_hook`, which [[term_raw]] and [[curses_start]] set. In a program that never uses `term_raw` the two behave the same; in one that does, `quit` cannot leave the user's terminal broken.
- [[die]], [[or_die]] and [[fail]] end through the same routine, so they clean up too.
- **libc programs:** like `sys_exit`, `quit` does not flush C stdio buffers. In a `main` program, call `ccall fflush, 0` first, or return from `main` instead.
- The name is `quit`, not `exit`, so that it does not collide with the C library's `exit` function in programs that link libc.
- Only the low 8 bits of the status reach the parent: `quit 256` looks like 0.

## Under the hood
```nasm
    ; quit 3  expands to:
    push 3
    pop rdi
    call nk_exit        ; if nk_exit_hook != 0: call it; then exit_group(rdi)
```
`nk_exit` aligns the stack before calling the hook, so the hook may be any System V function. See [[libnasmkit Routines]].

## See also
- [[sys_exit]]: the raw exit, no clean-up
- [[term_cleanup]]: the clean-up that runs
- [[die]], [[or_die]], [[fail]]: exits with a message
- [[term_raw]]
- [[Error Handling]]
