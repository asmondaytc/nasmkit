---
tags: [concept, abi]
---
# Stack Alignment

**Rule:** when you `call` a C function, `rsp` must be a multiple of 16. The ABI promises this to every function, and compiled C code relies on it. [[ccall]] and [[ccallf]] align the stack themselves before every call, so with nasmkit you only meet this rule when you write `call` by hand.

## Why it matters

The `call` instruction pushes an 8-byte return address. So inside a function, at its first instruction, `rsp` is 16n + 8. Compilers know this and lay out their stack frames so that their local variables are 16-byte aligned. Some SSE instructions that C code uses to save and copy data, `movaps` in particular, **fault** on an address that is not a multiple of 16.

So if you `call` a C function with `rsp` = 16n + 8, everything inside it is off by 8. Many functions never notice. Those that use aligned SSE stores on the stack crash with a segmentation fault. `printf` with a floating-point argument is the classic case:

```nasm
; align.asm - calls printf with a misaligned stack (do not copy this)
%include "ccall.inc"
extern printf
section .rodata
cstr fmt, "pi is about %f", 10
pi: dq 3.14159
section .text
global main
main:                           ; no cfunc: rsp is 16n+8 here
    lea rdi, [fmt]
    movsd xmm0, [pi]
    mov eax, 1                  ; one vector register used
    call printf                 ; rsp is not a multiple of 16
    xor eax, eax
    ret
```

```text
Segmentation fault         ./build/align
exit status: 139
```

In gdb, the crash is inside `printf`, on a `movaps` to the stack:

```text
Program received signal SIGSEGV, Segmentation fault.
0x00007ffff7dfade7 in printf () from /usr/lib/x86_64-linux-gnu/libc.so.6
#0  0x00007ffff7dfade7 in printf () from /usr/lib/x86_64-linux-gnu/libc.so.6
#1  0x0000000000401149 in main () at /home/you/asm/align.asm:13
=> 0x7ffff7dfade7 <printf+39>:	movaps XMMWORD PTR [rsp+0x50],xmm0
```

The same call through `ccallf` works, whatever the state of the stack:

```nasm
; alignok.asm - the same call through ccallf
%include "ccall.inc"
extern printf
section .rodata
cstr fmt, "pi is about %f", 10
pi: dq 3.14159
section .text
global main
cfunc main
    ccallf printf, {fmt}, {qword [pi]}
    xor eax, eax
cret
```

```text
pi is about 3.141590
```

What makes misalignment hard to find: the crash depends on the function, the C library version and the arguments. A program can work for months and crash after a library upgrade, or only when it prints a `double`.

## How ccall aligns the stack

`ccall` ends with [[ccall_raw]], which is:

```nasm
    push rsp                    ; the current rsp ...
    push qword [rsp]            ; ... stored twice
    and rsp, -16                ; round rsp down to a multiple of 16
    xor eax, eax                ; al = 0 vector registers (variadic-safe)
    call FUNC
    mov rsp, [rsp + 8]          ; one copy is always here: undo the rounding
```

`and rsp, -16` clears the low four bits, which moves `rsp` down by 0 or 8 bytes. The two copies of the old `rsp` sit just above, and whichever way the rounding went, one of them is at `[rsp + 8]` after the call. Keeping the saved value on the stack rather than in a register means a called function that wrongly changes a callee-saved register cannot corrupt the stack pointer. Because the alignment is computed at run time, `ccall` works at any stack depth: in `main`, in a callback, after your own pushes, in a `_start` program.

## The stack at the entry points

Measured with gdb (`p (long)$rsp % 16`):

| Where | `rsp % 16` |
|---|---|
| first instruction of `_start` | 0 (the kernel aligns it) |
| first instruction of `main`, or of any function called with `call` | 8 (the return address) |
| inside [[cfunc]], after its prologue (`push rbp` + 5 pushes) | 8 |

So inside a `cfunc` the stack is **not** aligned for a plain `call`. That is fine with `ccall`, which does not care. It also shows why you should not hand-write `call printf` in a `cfunc`.

## Calls that do not need alignment

- The `nk_*` routines in `libnasmkit.a` (behind [[print_udec]], [[read_file]], [[term_goto]] and the rest) only make system calls and do not use aligned SSE stores, so the library macros call them with a plain `call`. The two parts that call C libraries are handled too: the [[ncurses.inc]] helpers align the stack themselves, and the [[game.inc]] macros go through [[ccall]]. See [[libnasmkit Routines#Conventions]].
- System calls (`syscall`) do not care about `rsp` at all.
- Your own assembly functions do not care, unless they call C.

## Writing a call by hand

You need a hand-written call when a C function takes more than six integer arguments: [[ccall]] stops at six. Arguments 7 and up go on the stack, at `[rsp]`, `[rsp + 8]`, ... at the moment of the `call`, and `rsp` must still be a multiple of 16 there.

```nasm
; many.asm - a C call with more than six integer arguments
%include "ccall.inc"
extern printf

section .rodata
cstr fmt, "%d %d %d %d %d %d %d", 10

section .text
global main
cfunc main
    mov rbx, rsp                ; remember rsp (rbx is ours: cfunc saved it)
    and rsp, -16                ; align ...
    sub rsp, 16                 ; ... and keep it aligned: 2 stack args = 16 bytes
    mov qword [rsp], 6          ; argument 7 (first stack argument) at [rsp]
    mov qword [rsp + 8], 7      ; argument 8 at [rsp + 8]
    lea rdi, [fmt]              ; arguments 1-6 in registers
    mov esi, 1
    mov edx, 2
    mov ecx, 3
    mov r8d, 4
    mov r9d, 5
    xor eax, eax                ; no xmm arguments
    call printf
    mov rsp, rbx                ; drop the stack arguments and the padding
    xor eax, eax
cret
```

```text
1 2 3 4 5 6 7
```

The rules for stack arguments:

- Reserve a multiple of 16 bytes. With an odd number of stack arguments, add 8 bytes of padding (`sub rsp, 8*N` rounded up to 16).
- Argument 7 is at the **lowest** address, `[rsp]`.
- Put the values in place after the last change to `rsp`; do not push them after aligning unless you count the pushes.

## Keeping your own functions aligned

If you write functions that call C with plain `call`, keep track: each `push` and each `call` changes `rsp % 16` by 8. A function that starts with `push rbp` (8 + 8 = 16) is aligned again. With [[cfunc]] (six pushes) it is not; use `ccall`, or `sub rsp, 8` after the prologue. In most programs the simplest rule is: **call C only through `ccall`/`ccallf`**.

## See also
- [[ccall]], [[ccall_raw]], [[ccallf]], [[cfunc]]
- [[Registers and Calling Conventions]]
- [[Program Entry - _start vs main]]
- [[Troubleshooting#Segfault inside a C function]]
- [[Recipe - Call Any C Function]]
