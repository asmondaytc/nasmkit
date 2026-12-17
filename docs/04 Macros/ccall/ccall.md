---
tags: [macro, layer/ccall]
layer: "[[ccall.inc]]"
---
# ccall

Call a C function (libc, ncurses, GTK, SDL2 or your own) with up to six integer or pointer arguments, following the System V AMD64 calling convention. `ccall` loads the argument registers, aligns the stack, sets `al` for variadic functions and makes the call.

## Syntax
```nasm
ccall FUNC [, ARG1 [, ARG2 ... [, ARG6]]]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FUNC` | the function to call | a label declared with `extern` (or defined in your program), or a function pointer in rbx, r10 or r12–r15 (not rax or an argument register: see Notes) |
| `ARG1` … `ARG6` | integer or pointer arguments, in the C prototype's order | register (64-bit name), immediate (signed 32-bit), label, `qword [mem]` |

The arguments go into `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`, in that order. They may come from any registers in any combination: `ccall f, rsi, rdi` is safe, because the arguments pass through the stack first (see [[How Macro Arguments Are Passed]]).

## Result
- `rax` holds the return value. For a C `int`, use `eax` (the upper half of `rax` is undefined). For a `char` or `bool`, use `al`.
- A pointer comes back in `rax`; `NULL` is 0.
- A `double` result comes back in `xmm0`, not `rax` (see [[ccallf]] and [[Doubles and SSE Registers]]).
- A small struct of two integer fields comes back in `rax` and `rdx`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11 (the C function may change them all), xmm0–xmm15, flags
- **Preserves:** rbx, rbp, r12–r15, rsp (ccall itself uses no register beyond rax and the argument registers)

Keep values you need after the call in rbx, rbp or r12–r15. In a function of your own, save those first: [[cfunc]] does it.

## Example
```nasm
; l_ccall.asm - ccall.inc: call libc
%include "ccall.inc"

extern printf, getenv, strlen

cstr fmt,  "%s is %ld characters long", 10
cstr name, "HOME"

section .text
global main
cfunc main
    ccall getenv, name              ; rax = char* or NULL
    test rax, rax
    jz .done
    mov rbx, rax                    ; rbx survives C calls
    ccall strlen, rbx               ; libc strlen: rax = length
    ccall printf, fmt, name, rax
.done:
    xor eax, eax                    ; main returns 0
cret
```
Built with `tools/nkbuild` (it sees `global main` and links with gcc), run with `HOME=/home/user`:
```text
HOME is 10 characters long
```

## Notes
- **The program must define `main`**, not `_start`, when it calls libc or another C library. The C start-up code initialises the library before `main` runs. `nkbuild` links with `gcc -no-pie` when it sees `global main`. See [[Program Entry - _start vs main]] and [[Building with nkbuild#Linking rules]].
- **Strings must be NUL-terminated.** Define them with [[cstr]]. See [[Strings - Length vs NUL-terminated]].
- **Variadic functions work.** `printf`, `printw`, `g_snprintf`, `g_print` read `al` to learn how many vector registers hold arguments; `ccall` sets `eax` to 0. For `%f` and other double arguments use [[ccallf]].
- **Stack alignment is automatic.** The ABI requires `rsp` to be a multiple of 16 at the `call`. `ccall` forces this with `and rsp, -16`, whatever the stack held before, so you never count pushes. See [[Stack Alignment]].
- **Memory operands need `qword`.** `ccall f, qword [count]` passes the 8 bytes at `count`. `dword [x]` stops the build: `nasmkit macro argument dword [x] is not 64 bits: memory arguments must be qword (movzx/movsx a smaller value into a register first)`. For a C `int` parameter, passing a qword is fine: the callee reads only the low 32 bits. For a `long` parameter built from a 32-bit variable, load it first: `movsxd rax, dword [x]`.
- **Library variables are pointers.** `stdscr` in ncurses is a variable that holds a `WINDOW*`. Pass its value with `qword [stdscr]`, not the address `stdscr`.
- **Immediates are signed 32-bit.** A larger constant goes into a register first: `mov rax, 0x1234567890` then `ccall f, rax`.
- **No rsp-relative arguments.** `ccall f, qword [rsp + 8]` would read the wrong slot because the argument pushes move `rsp`, so it is an assembly error (`uses rsp, which the macro's own pushes change`). Copy the value to a register first. `rbp`-relative operands are fine.
- **At most six arguments.** A seventh stops the build: ``error: `ccall` takes 1 to 7 arguments, not 8``. Functions with stack arguments need a hand-written call: see [[ccall_raw]].
- **Calling through a pointer.** `ccall r12, rdi` calls the function whose address is in `r12`. Do not keep the pointer in `rax` (zeroed for `al` just before the call) or in an argument register the call loads; `rbx` and `r12`–`r15` are fine.
- **Name clashes with macros.** `io.inc` has a `strlen` macro. `ccall strlen, rbx` still calls the C function, because the name is not at the start of a line; a line starting with `strlen` runs the macro.

## Under the hood
The original `rsp` is kept in two stack slots rather than in a register, so even a called function that breaks the rules and changes `rbx` cannot make the caller restore a wrong stack pointer ([[ccall_raw#Under the hood]]).

```nasm
    ; ccall printf, fmt, name, rax  expands to:
    push fmt                ; arguments through the stack ...
    push name
    push rax
    pop rdx                 ; ... popped into the C argument registers
    pop rsi
    pop rdi
    push rsp                ; ccall_raw printf:
    push qword [rsp]        ;   two copies of the original rsp
    and rsp, -16            ;   align to 16 (one copy is now at [rsp + 8])
    xor eax, eax            ;   al = 0 vector registers
    call printf
    mov rsp, [rsp + 8]      ;   back to the original rsp
```

## See also
- [[ccallf]]: the same with `double` arguments
- [[ccall_raw]]: align and call, arguments already loaded
- [[cfunc]], [[cret]]: write `main` and callbacks
- [[g_signal_connect]]: built on `ccall`
- [[ccall.inc]]
- [[Registers and Calling Conventions]]
- [[Recipe - Call Any C Function]]
