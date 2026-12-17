---
tags: [macro, layer/ccall]
layer: "[[ccall.inc]]"
---
# ccall_raw

Call a C function whose argument registers you have already loaded. `ccall_raw` only aligns the stack, sets `al` to the number of vector registers used, calls, and restores the stack. [[ccall]] and [[ccallf]] are built on it.

## Syntax
```nasm
ccall_raw FUNC [, N_XMM]
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `FUNC` | the function to call | `extern` label, or a pointer in any register but `rax` (`rbx`, `r10`, `r12`–`r15` are the safe choices: they hold no argument) |
| `N_XMM` | how many `xmm` registers carry arguments (goes into `al`); default 0 | immediate 0–8 |

Load the arguments before `ccall_raw`: integers and pointers in `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`; doubles in `xmm0`–`xmm7`; floats in the low 32 bits of `xmm0`–`xmm7`.

## Result
The function's result: `rax` (integer, pointer) or `xmm0` (double, float).

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, xmm0–xmm15, flags
- **Preserves:** rbx, rbp, r12–r15, rsp (the macro itself changes only rax)

## Example
```nasm
; raw_ex.asm - ccall_raw, and a call with more than six integer arguments
%include "ccall.inc"

extern printf

section .rodata
cstr fmt1, "loaded by hand: %ld and %.1f", 10
cstr fmt7, "%ld %ld %ld %ld %ld %ld %ld", 10

section .text
global main
cfunc main
    ; 1. ccall_raw: the argument registers are already set up
    mov rdi, fmt1
    mov rsi, 99
    mov rax, __?float64?__(2.5)
    movq xmm0, rax
    ccall_raw printf, 1                 ; al = 1: one xmm register used

    ; 2. eight arguments (format + 7 numbers): the last two go on the stack
    mov rbx, rsp                        ; save rsp (cfunc saved rbx for us)
    and rsp, -16                        ; align to 16 ...
    sub rsp, 16                         ; ... room for 2 stack arguments
    mov qword [rsp], 6                  ; 7th argument
    mov qword [rsp + 8], 7              ; 8th argument
    mov rdi, fmt7                       ; 1st .. 6th in registers
    mov esi, 1
    mov edx, 2
    mov ecx, 3
    mov r8d, 4
    mov r9d, 5
    xor eax, eax                        ; no xmm arguments
    call printf
    mov rsp, rbx                        ; drop alignment and arguments

    xor eax, eax
cret
```
```text
loaded by hand: 99 and 2.5
1 2 3 4 5 6 7
```

## Notes
- **When to use it:** arguments computed straight into their registers in a hot loop (no push/pop round trip); `float` (single-precision) arguments, which [[ccallf]] cannot pass; a call where you already hold the values in `rdi`, `rsi` and so on.
- **Not for stack arguments.** `ccall_raw` runs `and rsp, -16` *after* anything you pushed, so pushed arguments would no longer sit at `[rsp]` when the function starts. For a 7th integer argument (or a 9th double), write the call by hand as in part 2 of the example: align first, reserve an even number of 8-byte slots so `rsp` stays a multiple of 16, store the stack arguments at `[rsp]`, `[rsp + 8]`…, set `al`, `call`, then restore `rsp`.
- **`N_XMM` is an upper bound.** The ABI asks for an upper bound on the vector registers used, so a slightly high value is harmless. It matters only for variadic functions; others ignore `al`.
- `FUNC` must not be in `rax` (overwritten with `N_XMM`). Any other register works, `rbx` included.

## Under the hood
```nasm
    ; ccall_raw printf, 1  expands to:
    push rsp                ; push the original rsp ...
    push qword [rsp]        ; ... twice: copies at orig-8 and orig-16
    and rsp, -16            ; rsp = orig-16 or orig-24, 16-aligned
    mov eax, 1              ; xor eax, eax  when N_XMM is 0
    call printf
    mov rsp, [rsp + 8]      ; [rsp + 8] holds a copy in both cases
```

`push rsp` stores the value `rsp` had before the push. After the second push the two copies sit just above the new `rsp`; `and rsp, -16` moves down by 0 or 8 bytes, so one copy is always at `[rsp + 8]`. No register holds the saved stack pointer, so a callee that wrongly changes `rbx` (or any register) cannot make `ccall_raw` restore a wrong `rsp`; only the register it changed is wrong afterwards. Here a function that sets `rbx` without saving it:

```nasm
; ccall_rbx.asm - a callee that breaks the rules and changes rbx
%include "ccall.inc"
%include "fmt.inc"

section .text
global _start

bad_callee:                     ; should save rbx, but does not
    mov rbx, 12345
    ret

_start:
    mov rbx, 1
    ccall bad_callee
    print "the stack survived; rbx is now %d\n", rbx
    sys_exit 0
```
```text
the stack survived; rbx is now 12345
```

## See also
- [[ccall]], [[ccallf]]: load the arguments for you
- [[Stack Alignment]]
- [[Registers and Calling Conventions]]
- [[Doubles and SSE Registers]]
- [[Recipe - Call Any C Function]]
