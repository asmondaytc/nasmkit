---
tags: [macro, layer/ccall]
layer: "[[ccall.inc]]"
---
# cfunc

Start a function that C code may call: `main`, a GTK signal handler, a `qsort` comparator, an SDL callback. `cfunc` defines the label, sets up `rbp` and saves every register C expects a function to preserve (rbx, r12–r15), so inside the function you may use all of them freely. End the function with [[cret]].

## Syntax
```nasm
cfunc NAME
    ; body: arguments arrive in rdi, rsi, rdx, rcx, r8, r9 / xmm0-xmm7
cret
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `NAME` | the function's label | an identifier (a normal, non-local label: local `.labels` inside the body belong to it) |

## Result
- Defines the label `NAME` at the start of the prologue.
- Pushes `rbp`, sets `rbp = rsp`, then pushes rbx, r12, r13, r14, r15.
- Does not touch the argument registers: `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` and `xmm0`–`xmm7` still hold the caller's arguments.
- Your return value goes in `rax`/`eax` (or `xmm0` for a double) before [[cret]].

## Registers
- **Clobbers:** nothing (only `rbp` and `rsp` change, by design)
- **Preserves:** all registers; rbx, rbp, r12–r15 are saved and restored by `cret`

## Example
```nasm
; qsort_ex.asm - sort with libc qsort and a comparator written in NASM
%include "ccall.inc"

extern qsort, printf

cstr fmt_num, "%ld "
cstr fmt_nl,  10

section .data
nums:   dq 42, -7, 19, 0, 1000, 3
NNUMS   equ ($ - nums) / 8

section .text
global main

; int by_value(const long *a, const long *b)  -> -1, 0 or 1
cfunc by_value
    mov rcx, [rdi]
    mov rdx, [rsi]
    xor eax, eax
    cmp rcx, rdx
    setg al                     ; eax = 1 if a > b
    setl cl
    movzx ecx, cl               ; ecx = 1 if a < b
    sub eax, ecx
cret

cfunc main
    ccall qsort, nums, NNUMS, 8, by_value

    xor ebx, ebx                ; rbx = index: C calls preserve it
.print:
    ccall printf, fmt_num, qword [nums + rbx*8]
    inc rbx
    cmp rbx, NNUMS
    jb .print
    ccall printf, fmt_nl
    xor eax, eax                ; return 0
cret
```
```text
-7 0 3 19 42 1000 
```

## Notes
- **What makes a function safe to hand to C.** The System V ABI lets a C caller assume that rbx, rbp, r12–r15 and rsp hold the same values after the call, and that the function returns with `ret`. GTK's main loop, `qsort` and the C start-up code that calls `main` all keep live data in those registers. A callback that changes `rbx` without restoring it corrupts the caller, usually as a crash far from the cause. `cfunc`/`cret` save and restore all six, so the body cannot break the rule by accident. rax, rcx, rdx, rsi, rdi, r8–r11 and all `xmm` registers are scratch: no need to save them.
- **`cfunc` does not export the name.** Write `global main` for `main` (that is also how `nkbuild` decides to link with gcc). Callbacks passed by address need no `global`.
- **Call C from inside with `ccall`, not a bare `call`.** After `cfunc`, `rsp` is 8 bytes off a 16-byte boundary (return address plus six pushes). [[ccall]] realigns the stack itself; a bare `call printf` here would run with a misaligned stack, which crashes functions that use aligned SSE instructions. See [[Stack Alignment]].
- **Local variables.** Reserve them with `sub rsp, N` after `cfunc` and address them through `rsp` or a saved pointer. Before `cret`, put `rsp` back where `cfunc` left it with `lea rsp, [rbp - 40]` (the five saved registers occupy `[rbp - 8]` to `[rbp - 40]`):
  ```nasm
  ; void show_square(long n)
  cfunc show_square
      sub rsp, 64                 ; 64-byte local buffer
      mov r12, rsp                ; r12 = buffer
      mov rbx, rdi                ; rbx = n
      imul rdi, rdi
      ccall snprintf, r12, 64, fmt, rbx, rdi
      ccall puts, r12
      lea rsp, [rbp - 40]         ; drop the locals before cret
  cret
  ```
  Called as `ccall show_square, 12` this prints `12 squared is 144`. Do not pass `rsp`-relative operands to macros; copy the address into a register as above.
- **Stack arguments** (a 7th integer argument and beyond) are at `[rbp + 16]`, `[rbp + 24]`, …
- **Returning from `main`** with `eax` = status runs the C library's exit path, which flushes `printf` buffers. Ending a libc program with [[sys_exit]] skips that, and unflushed output is lost.
- **One `cret` per path is not required.** Several exits can each end in `cret`, or jump to a shared label before one `cret`. Every path must leave `rsp` where `cfunc` left it.
- `cfunc` saves registers the body may not need. The cost is five pushes and five pops; for tiny hot callbacks you can write the function by hand as long as it follows the same rules.

## Under the hood
```nasm
    ; cfunc on_click  expands to:
on_click:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
```

## See also
- [[cret]]: the matching epilogue
- [[ccall]], [[ccallf]]: call C from inside
- [[g_signal_connect]]: hand a `cfunc` to GTK
- [[Program Entry - _start vs main]]
- [[Registers and Calling Conventions]]
- [[Clobbered Registers]]
- [[Stack Alignment]]
