---
tags: [concept, macros]
---
# How Macro Arguments Are Passed

Every nasmkit macro that takes arguments loads them the same way: it **pushes all of them onto the stack, then pops them into the target registers**. That one design choice explains what you may pass, what you may not, and why the order of registers never matters.

## The push/pop scheme

`sys_write STDOUT, msg, msg_len` expands to:

```nasm
    push 1                ; argument 1: STDOUT
    push msg              ; argument 2
    push msg_len          ; argument 3
    pop rdx               ; last pushed = argument 3
    pop rsi               ; argument 2
    pop rdi               ; argument 1
    mov eax, 1            ; SYS_write
    syscall
```

There are two loaders, used by every macro:

| Loader | Targets, in argument order | Used by |
|---|---|---|
| `__nk_load_sys` | `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9` | [[sys]] and every `sys_*` macro, [[print_lit]], [[eprint_lit]] |
| `__nk_load_c` | `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` | [[ccall]], [[ccallf]], [[invoke]], and every library macro that calls an `nk_*` routine ([[io.inc]], [[str.inc]], [[dir.inc]], [[buf.inc]] ...) |

[[ccallf]] passes doubles the same way: it pushes them, then pops them into `xmm0`–`xmm7` (see [[Doubles and SSE Registers]]).

## Any order is safe

Because every argument is read (pushed) before any target register is written (popped), an argument may live in *another argument's* target register:

```nasm
; anyorder.asm - macro arguments may come from any registers
%include "io.inc"

section .rodata
msg:     db "arguments in the 'wrong' registers still work", 10
msg_len  equ $ - msg

section .text
global _start
_start:
    ; Put fd in rsi, buffer in rdi, length in rdx: every one is in
    ; another argument's register.
    mov rsi, STDOUT
    lea rdi, [msg]
    mov rdx, msg_len
    sys_write rsi, rdi, rdx     ; still write(1, msg, msg_len)
    sys_exit 0
```

```text
arguments in the 'wrong' registers still work
```

The disassembly (`objdump -d -M intel build/anyorder`) shows why:

```nasm
    push   rsi                ; fd     (read before anything is overwritten)
    push   rdi                ; buffer
    push   rdx                ; length
    pop    rdx
    pop    rsi
    pop    rdi
    mov    eax, 0x1
    syscall
```

With plain `mov` instructions, `mov rdi, rsi` / `mov rsi, rdi` would have destroyed the buffer address. With push/pop you never need to think about it. The cost is a few one-byte instructions per call, which is nothing next to a system call.

## What you may pass

| Form | Example | Notes |
|---|---|---|
| 64-bit register | `rax`, `r12` | any of the sixteen, except `rsp` |
| immediate | `0`, `STDOUT`, `O_WRONLY \| O_CREAT`, `6*7`, `'A'` | must fit in **signed 32 bits**, see below |
| label | `msg`, `buffer + 16` | the address; requires non-PIE linking, see below |
| `equ` constant | `msg_len` | an immediate |
| 64-bit memory | `qword [fd]`, `qword [rbx + 8]`, `qword [r13 + rbx*8]` | the value stored there; **not** `rsp`-relative |

And what you may **not** pass:

| Form | What happens |
|---|---|
| 8/16/32-bit register (`al`, `ax`, `eax`, `r12d`) | `error: nasmkit macro argument eax is not 64 bits: use the 64-bit register (movzx/movsx into it first if needed)` |
| `byte`/`word`/`dword` memory (`dword [x]`) | `error: nasmkit macro argument dword [x] is not 64 bits: memory arguments must be qword (movzx/movsx a smaller value into a register first)` |
| a number outside the signed 32-bit range (`0xffffffff`) | `error: nasmkit macro argument 0xffffffff does not fit in a signed 32-bit immediate: mov it into a 64-bit register first` (see below) |
| an expression with a register (`rbx+1`) | `error: register set not valid for operand` (compute it first: `lea rax, [rbx+1]`) |
| an `xmm` register | not an integer; only [[ccallf]]'s double group accepts `xmm` registers |
| `rsp`, or memory addressed through `rsp` (`qword [rsp+8]`) | `error: nasmkit macro argument qword [rsp+8] uses rsp, which the macro's own pushes change: ...`: see below |

The first three are checked by the macros themselves (`__nk_check_arg` in `syscalls.inc`), because the arguments travel through 8-byte `push`/`pop`: a 2-byte `push ax` would assemble and leave `rsp` 6 bytes off, and a too-large immediate would be silently truncated. NASM may print its own error or warning on the same line after nasmkit's message; nasmkit's comes first and says what to do.

To pass a smaller value from memory, load it with zero- or sign-extension first:

```nasm
    movzx eax, byte [flags]     ; zero-extend into rax
    print_udec rax
    movsxd rax, dword [delta]   ; sign-extend a 32-bit int
    print_sdec rax
```

A memory operand without a size, `print_udec [n]`, is assembled as a `qword` push by NASM 3.01 and works. Write `qword` anyway: it says what you mean, and the same habit protects you in ordinary instructions where NASM's guess is not `qword` (see [[Troubleshooting#Unsized memory operands (operation size not specified)]]).

## String literals

A quoted string in a macro argument means different things depending on the quotes, following NASM's own rules:

| Written | Becomes | Example |
|---|---|---|
| `"text"` (double quotes) | a **pointer** to the text, stored NUL-terminated in `.rodata` | `str_eq rbx, "quit"` |
| `` `text` `` (backquotes) | a pointer, like double quotes, and `\n`, `\t`, `\e`… escapes are processed | `next_token cursor, `` ` \t` `` |
| `'c'` (single quotes) | a **character constant**: the number 99 | `str_chr rsi, ';'` |

So text can be passed straight to any macro that takes an address ([[str.inc]], [[map.inc]], [[sys_write]], [[invoke]] of your own procedures, [[print]]'s `%s` arguments) without defining it with [[cstr]] first. Each literal is stored once per use; for text used in many places, a [[cstr]] label is still tidier.

Escapes: NASM processes `\n` only inside **backquotes**. In `"tab\t"` the backslash and the `t` stay two characters. The **format** string of [[print]]/[[sprint]] is the exception: the formatter itself understands `\n`, `\t`, `\e`, so `print "x\n"` works with double quotes.

```nasm
; literals.asm - string literals as macro arguments
%include "str.inc"
%include "fmt.inc"

section .data
cursor: dq list
list:   db "a,b;;c", 0

section .text
global _start
_start:
    lea rbx, [list]
    str_starts rbx, "a,b"           ; "..." -> pointer to the text "a,b"
    mov r12, rax
    str_chr rbx, ';'                ; '...' -> the character code 59
    sub rax, rbx
    print "starts=%d, first ';' at offset %d\n", r12, rax
.next:
    next_token cursor, ",;"         ; delimiters given as a literal
    test rax, rax
    jz .done
    print "[%S] ", rax, rdx
    jmp .next
.done:
    sys_write STDOUT, `\n`, 1       ; backquotes: \n is a newline
    sys_write STDOUT, "tab\t", 5    ; double quotes: \t stays two characters
    sys_write STDOUT, `\n`, 1
    sys_exit 0
```
```text
$ ./build/literals
starts=1, first ';' at offset 3
[a] [b] [c] 
tab\t
```

`sys_write STDOUT, "tab\t", 5` writes the five bytes `t a b \ t`, as the last line shows.

## Why rsp-relative arguments break

Each `push` moves `rsp` down by 8 before the next argument is read. An operand such as `qword [rsp]` would therefore mean something different for each argument, and something different from what it meant on the line before the macro: in `print_udec qword [rsp]`, the macro first pushes `STDOUT` (1), so `[rsp]` would be that 1, not what you meant. `rsp` itself as an argument has the same problem.

Because this would silently use the wrong value, every nasmkit macro refuses arguments that mention `rsp`:

```text
/home/you/asm/rspbad.asm:5: error: nasmkit macro argument qword [rsp] uses rsp, which the macro's own pushes change: copy it first (mov rax, rsp / lea rax, [rsp+N]) and pass rax
```

Copy the value or address into a register first, then pass the register:

```nasm
; rsparg.asm - pass rsp-based values through a register
%include "io.inc"

section .text
global _start
_start:
    mov rax, [rsp]              ; argc: copy it out first
    print_udec rax
    print_nl
    sys_exit 0
```

```text
$ ./build/rsparg a b
3
```

For an address on the stack, use `lea rax, [rsp + N]` and pass `rax`. `rbp`-relative operands (`qword [rbp - 8]`) are fine: `rbp` does not move. The check looks for `rsp` as a whole word, so labels like `rspx` are not affected.

## The 32-bit immediate limit

In 64-bit mode, `push` takes at most a 32-bit immediate and sign-extends it to 64 bits. So:

- `-1`, `0x7fffffff`, `-2147483648` work.
- `0xffffffff` does not fit (it is 4294967295, above 2³¹−1). A plain `push` would sign-extend it to `0xffffffffffffffff`; nasmkit macros refuse it instead.
- `0x123456789` does not fit either (it would be truncated to its low 32 bits): also refused.

Only numeric literals can be checked this way. A `%define` or `equ` constant that is too large still gets only NASM's warning, `signed dword exceeds bounds`; treat that warning as an error.

```nasm
; imm.asm - immediates in macro arguments are signed 32-bit
%include "io.inc"

section .text
global _start
_start:
    print_hex 0x7fffffff        ; fits: prints 0x7fffffff
    print_nl
    mov rbx, 0xffffffff         ; mov to a register takes any 64-bit value
    print_hex rbx
    print_nl
    mov rbx, 0x123456789
    print_hex rbx
    print_nl
    sys_exit 0
```

```text
built: /home/you/asm/build/imm
0x7fffffff
0xffffffff
0x123456789
```

Writing `print_hex 0xffffffff` directly stops the build:

```text
/home/you/asm/imm2.asm:5: error: nasmkit macro argument 0xffffffff does not fit in a signed 32-bit immediate: mov it into a 64-bit register first
/home/you/asm/imm2.asm:5: warning: signed dword exceeds bounds [-w+number-overflow]
```

Load large constants into a register with `mov` (which accepts a full 64-bit immediate) and pass the register.

## Labels and non-PIE linking

`push msg` pushes the address of `msg` as a 32-bit immediate. That only works if the address is known at link time and fits in 32 bits, which is true for an ordinary (non-PIE) executable: Linux loads it at `0x400000`. [[Building with nkbuild|nkbuild]] links that way: `ld` does by default, and it passes `-no-pie` to `gcc`.

A position-independent executable (PIE), the default for `gcc`, is loaded at a random address that is only known at run time. Linking a nasmkit object as PIE fails:

```text
relocation R_X86_64_32S against `.rodata' can not be used when making a PIE object; recompile with -fPIE
```

Shared libraries (`.so`) have the same restriction, so nasmkit code cannot go into one as it is.

Plain memory references such as `mov rax, [counter]` are RIP-relative because [[syscalls.inc]] sets `default rel`; those would be fine in a PIE. It is the label-as-immediate (`push label`, `mov eax, label`) and `[label + reg*8]` addressing that need non-PIE.

## Proc argument and local names

Inside a [[proc]], argument and [[local]] names are `rbp`-relative addresses, so they are fine as macro arguments: `print_udec qword [count]` or `invoke f, [count]` pushes `[rbp - 16]`, and `rbp` does not move. (A bare `[count]` works because `push` defaults to `qword`; `qword [count]` says so.)

## The stack below rsp

The pushes write to the stack just below `rsp` (8 bytes per argument, more inside `ccall`). Any data you have stored below `rsp` without moving `rsp` (the "red zone" that the ABI allows leaf functions to use) is overwritten by the next macro. Reserve stack space with `sub rsp, N` before using it.

## See also
- [[Clobbered Registers]]
- [[Registers and Calling Conventions]]
- [[Stack Alignment]]
- [[Building with nkbuild#Linking rules]]
- [[Recipe - Add a New Macro]]
- [[Troubleshooting]]
