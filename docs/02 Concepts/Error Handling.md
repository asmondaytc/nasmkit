---
tags: [concept, errors]
---
# Error Handling

System calls report failure by returning a negative number, `-errno`, in `rax`. [[io.inc]] has the tools built on that: [[jerr]] to branch, [[or_die]] and [[die]] to report and exit, [[eprint_errno]] to report and carry on, [[errno_str]] to get the text for a message of your own, and [[fail]] to exit with your own message.

## The -errno convention

Every system call returns one value in `rax`:

| `rax` | Meaning |
|---|---|
| 0 … 2⁶³−1 | success: a count, a file descriptor, an address, ... |
| −4095 … −1 | failure: the value is `-errno` |

`-2` is `-ENOENT` ("No such file or directory"), `-9` is `-EBADF` ("Bad file descriptor"), `-13` is `-EACCES` ("Permission denied"). The constants are defined in [[syscalls.inc]] (`ENOENT`, `EBADF`, ...) and listed in [[Errno Values]]; `man 3 errno` has them all.

### Why −4095 and not "any negative number"

Some calls return values that look negative when they succeed: [[sys_mmap]] returns an address, and a large unsigned count is negative as a signed number. The kernel never uses more than 4095 error codes, and the top 4095 addresses of the address space can never be valid. So the exact test is "is `rax` in −4095 … −1?", which as an *unsigned* comparison is "is `rax` ≥ −4095?":

```nasm
    cmp rax, -4095
    jae .error                  ; unsigned >=: rax is -4095 .. -1
```

That is exactly what [[jerr]] expands to. `test rax, rax` / `js .error` works for most calls, but is wrong for `mmap` and other calls that return addresses.

## The tools

| Macro | Does | Returns? |
|---|---|---|
| `jerr LABEL` | jump to `LABEL` if `rax` is an error | yes |
| `or_die "message"` | if `rax` is an error: print `message: <reason> (errno N)` to stderr, exit with status 1 | yes, when `rax` is not an error |
| `die "message"` | the same, unconditionally; `rax` must hold `-errno` | never |
| `eprint_errno` | print the reason for the `-errno` in `rax` to stderr (no newline) | yes |
| `errno_str ERR` | `rax` = the reason as a C string (`ERR` may be `-errno` or `errno`), for [[print]] `%s` | yes |
| `fail "message"` | print `message` and a newline to stderr, exit with status 1 | never |
| `quit STATUS` | exit with `STATUS`, running the same clean-up as the three above | never |

The message of `or_die`, `die` and `fail` takes the same arguments as `db`: `or_die "cannot open ", "input"`, or with byte values.

## All of them in one program

```nasm
; errs.asm - the error-handling tools side by side
%include "io.inc"

section .rodata
cstr missing, "/no/such/file"

section .text
global _start
_start:
    ; 1. look at the raw value
    sys_open missing, O_RDONLY
    mov rbx, rax
    print_lit "raw result: "
    print_sdec rbx
    print_nl

    ; 2. branch on it with jerr, report it with eprint_errno, carry on
    sys_close 99                ; fd 99 is not open
    jerr .close_failed
    print_lit "closed", 10
    jmp .next
.close_failed:
    mov rbx, rax                ; save -errno: eprint_lit overwrites rax
    eprint_lit "close(99): "
    mov rax, rbx
    eprint_errno
    eprint_lit 10
.next:
    ; 3. or_die: no-op on success ...
    sys_getpid
    or_die "getpid"
    print_lit "getpid succeeded", 10

    ; ... and print + exit 1 on failure
    sys_open missing, O_RDONLY
    or_die "cannot open /no/such/file"
    print_lit "never printed", 10
    sys_exit 0
```

```text
raw result: -2
close(99): Bad file descriptor
getpid succeeded
cannot open /no/such/file: No such file or directory (errno 2)
exit status: 1
```

(`exit status` is from `echo "exit status: $?"` after the run.)

### The trap: anything between the call and the check overwrites rax

In the `.close_failed` branch above, `rax` is saved before `eprint_lit`. Without that:

```nasm
.close_failed:
    eprint_lit "close(99): "    ; a write: rax = 11, the bytes written
    eprint_errno                ; reports errno 11...
```

```text
close(99): Unknown error
```

`eprint_lit` is a `write` system call, so `rax` became 11 (bytes written). `eprint_errno` negated it and looked up errno −11, which does not exist. The rule: check or save `rax` **immediately** after the call that can fail. [[or_die]] and [[die]] save it themselves before printing the message, so `or_die` right after the call is always safe.

### fail: your own message

`fail` is for errors that are not system-call errors: bad usage, bad input.

```nasm
; failex.asm - fail: a plain message and exit status 1
%include "io.inc"

section .text
global _start
_start:
    mov rax, [rsp]              ; argc
    cmp rax, 2
    jae .ok
    fail "usage: failex NAME"
.ok:
    print_lit "ok", 10
    sys_exit 0
```

```text
$ ./build/failex
usage: failex NAME
$ echo $?
1
$ ./build/failex x
ok
```

## Patterns

**Exit on any error** (scripts and small tools):

```nasm
    sys_open r12, O_RDONLY
    or_die "cannot open input"
    mov r13, rax                ; fd
```

**Retry when interrupted** (calls that wait):

```nasm
.again:
    sys_read r13, buf, BUFSZ
    cmp rax, -EINTR
    je .again
    jerr .read_error
```

**Report and continue** (a tool that processes several files, like `examples/cat.asm`):

```nasm
.next_file:
    sys_open qword [r14], O_RDONLY
    jerr .open_failed
    ...
.open_failed:
    mov rbx, rax                ; keep -errno
    eprint_cstr qword [r14]     ; the file name
    eprint_lit ": "
    mov rax, rbx
    eprint_errno
    eprint_lit 10
    mov r15, 1                  ; remember to exit with 1 at the end
    jmp .advance
```

**Test for one specific error:**

```nasm
    sys_mkdir dir, 0755o
    cmp rax, -EEXIST
    je .already_there           ; fine: the directory exists
    or_die "mkdir"
```

## Limits

- The message table in `libnasmkit.a` covers 62 errno values (all those defined in `syscalls.inc`) (see [[Errno Values]]): all the common ones. Any other code prints `Unknown error`; `or_die` and `die` still print the number, for example `Unknown error (errno 121)`.
- `or_die`, `die`, `fail` and `quit` end the program through the library routine `nk_exit`. If the program put the terminal in raw mode with [[term_raw]] or started curses with [[curses_start]], the terminal is restored (mode, colours, cursor, main screen) first, so an error in a full-screen program does not leave the shell unusable; `die`, `or_die` and `fail` do it before printing, so their message stays visible on the normal screen. [[sys_exit]] does not do that clean-up. See [[term_ansi.inc]] and [[libnasmkit Routines#nk_leave_screen]].
- None of them flushes the C library's buffers. In a program that uses `printf`, output still in the buffer is lost. Call `ccall fflush, 0` before them if that matters.
- `eprint_errno` and the error output go straight to fd 2 (stderr) with `write`; they are not buffered.

## Errors from C library functions

C functions do **not** return `-errno`. Most return −1 or `NULL` and store the error code in the C variable `errno`, which is per-thread; `__errno_location()` returns its address. nasmkit's error macros do not apply. Use `perror` or read `errno` yourself:

```nasm
; cerr.asm - errors from C library functions: -1 or NULL, plus errno
%include "ccall.inc"
%include "io.inc"
extern fopen, perror, __errno_location

section .rodata
cstr missing, "/no/such/file"
cstr mode_r,  "r"
cstr what,    "fopen"

section .text
global main
cfunc main
    ccall fopen, missing, mode_r
    test rax, rax               ; fopen returns NULL on failure
    jnz .opened
    ccall __errno_location      ; rax = &errno (a per-thread int)
    mov ebx, [rax]              ; read errno now, before another call changes it
    ccall perror, what          ; "fopen: No such file or directory"
    print_lit "errno = "
    print_udec rbx
    print_nl
    mov eax, 1
    jmp .out
.opened:
    xor eax, eax
.out:
cret
```

```text
fopen: No such file or directory
errno = 2
```

Library-specific errors (GTK's `GError`, `SDL_GetError()`) have their own mechanisms; see the layer notes.

## See also
- [[jerr]], [[or_die]], [[die]], [[eprint_errno]], [[errno_str]], [[fail]]
- [[Errno Values]]
- [[Linux System Calls]]
- [[Clobbered Registers]]
- [[Troubleshooting]]
