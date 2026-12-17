---
tags: [concept]
---
# Registers and Calling Conventions

x86-64 has sixteen 64-bit general-purpose registers. Which register carries which argument, and which registers a call may destroy, is fixed by two conventions: the **System V AMD64 ABI** for calls between functions, and the **Linux syscall convention** for calls into the kernel. nasmkit's macros follow both, so you mostly need to know which registers survive a macro: see [[Clobbered Registers]].

## Register names

Each 64-bit register can also be used as a 32-, 16- or 8-bit register: the low part of the same register.

| 64-bit | 32-bit | 16-bit | 8-bit (low) | 8-bit (bits 8–15) | Traditional role |
|---|---|---|---|---|---|
| `rax` | `eax` | `ax` | `al` | `ah` | accumulator; return value; syscall number |
| `rbx` | `ebx` | `bx` | `bl` | `bh` | base; callee-saved |
| `rcx` | `ecx` | `cx` | `cl` | `ch` | counter (`loop`, `rep`, shift count in `cl`); 4th C argument |
| `rdx` | `edx` | `dx` | `dl` | `dh` | data; high half of `mul`/`div`; 3rd argument |
| `rsi` | `esi` | `si` | `sil` | | source index; 2nd argument |
| `rdi` | `edi` | `di` | `dil` | | destination index; 1st argument |
| `rbp` | `ebp` | `bp` | `bpl` | | frame pointer; callee-saved |
| `rsp` | `esp` | `sp` | `spl` | | stack pointer |
| `r8` | `r8d` | `r8w` | `r8b` | | 5th argument |
| `r9` | `r9d` | `r9w` | `r9b` | | 6th argument |
| `r10` | `r10d` | `r10w` | `r10b` | | 4th **syscall** argument; scratch |
| `r11` | `r11d` | `r11w` | `r11b` | | scratch; destroyed by `syscall` |
| `r12`–`r15` | `r12d`–`r15d` | `r12w`–`r15w` | `r12b`–`r15b` | | callee-saved |

Also: `rip` (instruction pointer, not directly writable), `rflags` (the flags: zero, carry, sign, overflow...), and the 16 SSE registers `xmm0`–`xmm15` for floating point (see [[Doubles and SSE Registers]]).

`ah`, `bh`, `ch`, `dh` cannot be used in the same instruction as `sil`, `dil`, `bpl`, `spl` or `r8b`–`r15b`; NASM reports an error if you try. You rarely need them.

## Writing part of a register

The rule that surprises everyone:

- Writing a **32-bit** register **clears the upper 32 bits** of the 64-bit register.
- Writing an **8-bit or 16-bit** register leaves the other bits unchanged.

```nasm
; regs.asm - what writing part of a register does to the rest
%include "io.inc"

section .text
global _start
_start:
    mov rbx, -1                 ; rbx = 0xffffffffffffffff
    mov bl, 0x12                ; 8-bit write: upper 56 bits kept
    print_hex rbx
    print_nl

    mov rbx, -1
    mov bx, 0x1234              ; 16-bit write: upper 48 bits kept
    print_hex rbx
    print_nl

    mov rbx, -1
    mov ebx, 0x12345678         ; 32-bit write: upper 32 bits CLEARED
    print_hex rbx
    print_nl

    mov ebx, -1                 ; a common way to get 0x00000000ffffffff
    print_hex rbx
    print_nl

    movsx rbx, bl               ; sign-extend the low byte (0xff = -1)
    print_sdec rbx
    print_nl
    movzx ebx, bl               ; zero-extend it
    print_udec rbx
    print_nl
    sys_exit 0
```

```text
0xffffffffffffff12
0xffffffffffff1234
0x12345678
0xffffffff
-1
255
```

Consequences you will use:

- `xor eax, eax` sets all of `rax` to 0, and is shorter than `xor rax, rax`. Same for `mov eax, 5`. NASM even turns `mov rax, 5` into `mov eax, 5` for you.
- To load a byte or word into a full register, use `movzx` (zero-extend) or `movsx` (sign-extend): `movzx eax, byte [buf]`. `mov al, [buf]` leaves garbage in the upper bits.
- A C `int` argument arrives in `edi`, `esi`, ...; the upper half of `rdi` is undefined. Use the 32-bit name (`mov r12d, edi`) or extend it (`movsxd r12, edi` for a signed int).

## Calling a C function: System V AMD64 ABI

Used by every C library on Linux, and by the `nk_*` routines in `libnasmkit.a`.

| What | Where |
|---|---|
| integer/pointer arguments 1–6 | `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` |
| more integer arguments | on the stack, pushed right to left |
| floating-point arguments 1–8 | `xmm0`–`xmm7` |
| variadic functions (`printf`) | `al` = number of `xmm` registers used (an upper bound is fine) |
| integer/pointer result | `rax` (and `rdx` for 128-bit results) |
| floating-point result | `xmm0` |
| stack at the `call` | `rsp` a multiple of 16 ([[Stack Alignment]]) |
| red zone | the 128 bytes below `rsp` may be used by a leaf function without moving `rsp` |

[[ccall]] loads `rdi`…`r9` from its arguments, aligns the stack and sets `al`. [[ccallf]] adds `xmm0`–`xmm7`. See [[Recipe - Call Any C Function]].

## Calling the kernel: the syscall convention

| What | Where |
|---|---|
| system call number | `rax` (`eax`) |
| arguments 1–6 | `rdi`, `rsi`, `rdx`, **`r10`**, `r8`, `r9` |
| result | `rax`: a value ≥ 0, or `-errno` (−4095 … −1) on failure |
| destroyed by the `syscall` instruction | `rcx` (gets the return address), `r11` (gets the saved flags) |

The only difference from the C convention is the 4th argument: `r10` instead of `rcx`, because `syscall` itself overwrites `rcx`. The [[sys]] macro and every `sys_*` macro do this for you. See [[Linux System Calls]].

## Who saves what

| Register | Across a C call (System V) | Across a `syscall` | Across a nasmkit macro |
|---|---|---|---|
| `rax` | destroyed (result) | destroyed (result) | destroyed |
| `rbx` | **preserved** | preserved | **preserved** |
| `rcx` | destroyed | destroyed | destroyed |
| `rdx` | destroyed | preserved unless an argument | destroyed |
| `rsi`, `rdi` | destroyed | preserved unless an argument | destroyed |
| `rbp` | **preserved** | preserved | **preserved** |
| `rsp` | preserved | preserved | preserved |
| `r8`, `r9`, `r10` | destroyed | preserved unless an argument | destroyed |
| `r11` | destroyed | destroyed | destroyed |
| `r12`–`r15` | **preserved** | preserved | **preserved** |
| `xmm0`–`xmm15` | destroyed | preserved | destroyed by `ccall`/`ccallf`; most others do not use them, and the few that do ([[print]], the memory searches, `sha256`, [[regex.inc]] ...) name them in their note ([[Clobbered Registers]]) |
| flags | destroyed | destroyed | destroyed |

"Preserved" (callee-saved) means: if a function uses the register, it must save it first and restore it before returning. "Destroyed" (caller-saved, scratch) means: if *you* need the value after the call, save it yourself, or keep it in a preserved register.

That gives the working rule for nasmkit programs: **keep long-lived values in `rbx`, `rbp`, `r12`, `r13`, `r14`, `r15`**. Six registers are usually enough; use memory (`.bss` variables) for the rest.

The other side of the contract: a function that C calls (`main`, a GTK callback, a `qsort` comparator) must itself preserve `rbx`, `rbp`, `r12`–`r15`. [[cfunc]] and [[cret]] save and restore all of them for you; a [[proc]] saves the ones you list with [[uses]].

## Cheat sheet

| Need | Register |
|---|---|
| a value that survives macros and C calls | `rbx`, `r12`, `r13`, `r14`, `r15` (`rbp` too, if you are not using it as a frame pointer) |
| a scratch value between two macros | `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` |
| the result of a syscall or C call | `rax` (`xmm0` for a double) |
| `argc` / `argv` at `_start` | `[rsp]` / `rsp + 8` ([[Program Entry - _start vs main]]) |
| `argc` / `argv` in `main` | `edi` / `rsi` |
| shift count | `cl` |
| `mul`, `div`, `idiv` | `rdx:rax`; clear `rdx` (`xor edx, edx`) before an unsigned `div`, `cqo` before `idiv` |
| `rep movsb` / `rep stosb` | `rdi` destination, `rsi` source, `rcx` count, `al` byte for `stosb` |
| a loop counter that survives macros | `rbx` or `r12`–`r15`, **not** `rcx` (the `loop` instruction's counter is destroyed by every syscall) |

## See also
- [[Clobbered Registers]]
- [[Linux System Calls]]
- [[How Macro Arguments Are Passed]]
- [[Stack Alignment]]
- [[Doubles and SSE Registers]]
- [[ccall]], [[cfunc]], [[proc]], [[invoke]]
