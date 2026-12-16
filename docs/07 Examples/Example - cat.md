---
tags: [example, layer/syscalls, layer/io]
source: examples/cat.asm
---
# Example - cat

A working `cat(1)`: it copies each file named on the command line to standard output, or copies standard input when there are no arguments. Like the real `cat`, it reports a file it cannot open and carries on with the next one, then exits with status 1. No libc.

**Shows:** walking `argv` at `_start`, [[sys_open]] / [[sys_read]] / [[sys_write]] / [[sys_close]], the short-write loop, [[jerr]], [[or_die]], [[eprint_errno]], [[eprint_cstr]], a subroutine that saves its registers.

## Build and run

```sh
tools/nkbuild examples/cat.asm
examples/build/cat FILE...
printf 'piped in\n' | examples/build/cat
```

`make run-cat` builds it and runs it with no arguments, so it copies what you type until Ctrl+D. F5 in Lite XL does the same.

```text
$ printf 'one\ntwo\n' > a.txt; printf 'three\n' > b.txt
$ examples/build/cat a.txt nope b.txt; echo "exit=$?"
one
two
cat: nope: No such file or directory
three
exit=1
$ printf 'piped in\n' | examples/build/cat
piped in
```

## The source

```nasm
; cat.asm - concatenate files to stdout, like cat(1). No libc.
;   cat [FILE]...     with no FILE, copies stdin
; Shows: argv access in _start, open/read/write/close, partial writes,
; errno reporting, and continuing after an error like the real cat.

%include "io.inc"

%define BUFSZ 65536

section .bss
buf:    resb BUFSZ
status: resq 1                  ; exit status: 1 if any file failed

section .text
global _start

_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv
    cmp r12, 1
    ja .files
    xor edi, edi                ; no arguments: stdin
    call copy_fd
    sys_exit 0

.files:
    mov r14, 1                  ; argv index
.next:
    cmp r14, r12
    jae .done
    mov r15, [r13 + r14*8]      ; path
    sys_open r15, O_RDONLY
    jerr .open_failed
    mov rbx, rax
    mov rdi, rbx
    call copy_fd
    sys_close rbx
    jmp .advance
.open_failed:
    push rax
    eprint_lit "cat: "
    eprint_cstr r15
    eprint_lit ": "
    pop rax
    eprint_errno
    eprint_lit 10
    mov qword [status], 1
.advance:
    inc r14
    jmp .next
.done:
    sys_exit qword [status]

; -----------------------------------------------------------------------------
; copy_fd(fd) - copy everything from fd to stdout
; -----------------------------------------------------------------------------
copy_fd:
    push rbx
    push r12
    push r13
    mov rbx, rdi                ; rbx = input fd
.read:
    sys_read rbx, buf, BUFSZ
    or_die "cat: read"
    test rax, rax
    jz .eof
    lea r13, [buf]              ; r13 = next byte to write
    mov r12, rax                ; r12 = bytes left
.write:                         ; write() may write less than asked: loop
    sys_write STDOUT, r13, r12
    or_die "cat: write"
    add r13, rax
    sub r12, rax
    jnz .write
    jmp .read
.eof:
    pop r13
    pop r12
    pop rbx
    ret
```

## Walkthrough

### Data
`buf` is a 64 KiB buffer in `.bss`: zero-filled when the program starts and taking no space in the executable. `status` holds the exit status and becomes 1 when any file fails. See [[Sections and Data]].

### argc and argv
```nasm
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv
```
At `_start`, `[rsp]` is `argc` and the `argv` pointers start at `rsp + 8`. `r13` now points at that array, so `[r13 + r14*8]` is `argv[r14]`. The values go into `r12`-`r15` because system calls and `io.inc` macros never change those registers ([[Clobbered Registers]]). See [[Recipe - Process Command-Line Arguments]].

### No arguments: stdin
`xor edi, edi` puts file descriptor 0 (`STDIN`) in `rdi`, the first argument register, then `call copy_fd`. `copy_fd` is an ordinary function using the System V convention: argument in `rdi` ([[Registers and Calling Conventions]]).

### Opening each file
```nasm
    sys_open r15, O_RDONLY
    jerr .open_failed
```
[[sys_open]] returns a file descriptor in `rax`, or `-errno` on failure. [[jerr]] jumps when `rax` is in the error range -4095..-1. The constants are in [[File and IO Constants]]; the error convention is in [[Error Handling]].

### Reporting an error and carrying on
```nasm
.open_failed:
    push rax
    eprint_lit "cat: "
    eprint_cstr r15
    eprint_lit ": "
    pop rax
    eprint_errno
```
[[eprint_errno]] prints the text for the error in `rax` ("No such file or directory"). The printing macros before it clobber `rax`, so it is saved with `push` and restored with `pop` first. [[eprint_lit]] writes a literal to stderr and [[eprint_cstr]] writes the NUL-terminated file name. Unlike [[or_die]], nothing here exits: the loop continues with the next file.

### Exit status from memory
`sys_exit qword [status]` passes a memory operand straight to [[sys_exit]]. Memory operands need the explicit `qword` size ([[How Macro Arguments Are Passed]]).

### copy_fd: saving registers
`copy_fd` uses `rbx`, `r12` and `r13`, which the caller expects to survive, so it pushes them on entry and pops them in reverse order before `ret`.

### Reading
```nasm
    sys_read rbx, buf, BUFSZ
    or_die "cat: read"
    test rax, rax
    jz .eof
```
[[sys_read]] returns the number of bytes read, 0 at end of file, or `-errno`. [[or_die]] stops the program with a message on an error (for example reading a directory gives "cat: read: Is a directory (errno 21)").

### The short-write loop
```nasm
.write:
    sys_write STDOUT, r13, r12
    or_die "cat: write"
    add r13, rax
    sub r12, rax
    jnz .write
```
[[sys_write]] can write fewer bytes than asked, especially to pipes and sockets. The loop moves the pointer forward by what was written and tries again until nothing is left. Writing into a closed pipe gives `-EPIPE`; in practice the kernel's `SIGPIPE` ends the program first.

## Things to try

1. Add a `-n` option that numbers lines. The easy way is the buffered line reader: see [[Recipe - Read a File Line by Line]].
2. Treat the argument `-` as "read stdin here", like the real `cat`. Compare the first two bytes of the argument: `cmp word [r15], '-'` checks for `-` followed by a NUL byte.
3. Change `BUFSZ` to 16 and run `cat` on a large file. It still works, only slower, because of the loops.
4. Count the bytes copied and print the total to stderr at the end with [[eprint_udec]].
5. Replace the open-read-close sequence with [[read_file]] and a single [[sys_write]] loop. What happens with a file larger than memory?

## See also
- [[Example - wc]]: the same argument loop with the line reader
- [[Recipe - Process Command-Line Arguments]]
- [[Errno Values]]
- [[sys_openat]]: open relative to a directory
