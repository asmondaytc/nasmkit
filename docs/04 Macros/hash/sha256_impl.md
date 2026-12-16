---
tags: [macro, layer/hash]
layer: "[[hash.inc]]"
---
# sha256_impl

Choose which SHA-256 block routine the library uses: the one with the CPU's SHA instructions (SHA-NI) or the plain one. `rax` = the one now in use. Normally not needed: the first SHA-256 call chooses by itself.

## Syntax
```nasm
sha256_impl MODE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `MODE` | `SHA_AUTO` (SHA-NI if the CPU has it and `NK_NO_SHANI` is not set), `SHA_PLAIN`, or `SHA_SHANI` (plain if the CPU lacks it) | immediate, register, `qword [mem]` |

## Result
- `rax` = `SHA_PLAIN` (1) or `SHA_SHANI` (2): the routine every later SHA-256 call uses.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp, the `xmm` registers

## Example
```nasm
; sha256_impl.asm - the same digest from both block routines, and their speed
%include "hash.inc"
%include "fmt.inc"
%include "heap.inc"
%include "time.inc"

%define SIZE 64 * 1024 * 1024

section .bss
digest: resb SHA256_LEN
hex:    resb SHA256_HEX_LEN + 1
buf:    resq 1

section .text
global _start
_start:
    mem_alloc_zero SIZE
    mov [buf], rax
    sha256_impl SHA_PLAIN
    call run
    sha256_impl SHA_SHANI               ; plain again if the CPU lacks it
    call run
    sys_exit 0

; run - hash the buffer with the routine in use, print digest and speed
run:
    push rbx
    push r12
    push r12
    mov rbx, rax                        ; SHA_PLAIN or SHA_SHANI
    time_mono
    mov r12, rax
    sha256 qword [buf], SIZE, digest
    time_mono
    sub rax, r12                        ; nanoseconds
    mov rcx, rax
    mov eax, SIZE * 1000 / 1000000      ; MB/s = bytes * 1000 / ns
    imul rax, rax, 1000000
    xor edx, edx
    div rcx
    mov r12, rax
    hex_encode hex, digest, SHA256_LEN
    .if rbx == SHA_SHANI
        print "SHA-NI: %s %d MB/s\n", hex, r12
    .else
        print "plain:  %s %d MB/s\n", hex, r12
    .endif
    pop r12
    pop r12
    pop rbx
    ret
```
```text
plain:  3b6a07d0d404fab4e23b6d34bc6696a6a312dd92821332385e5af7c01c421351 331 MB/s
SHA-NI: 3b6a07d0d404fab4e23b6d34bc6696a6a312dd92821332385e5af7c01c421351 2292 MB/s
```

## Notes
- **Testing and benchmarking:** both routines must give the same digests; this is how `tests/checks/hash.sh` and this example run each of them.
- **`NK_NO_SHANI=1`** in the environment makes `SHA_AUTO` (and so the automatic first choice) take the plain routine, without changing the program: `NK_NO_SHANI=1 ./sha256sum file`. Any value except empty and `0` counts. It is read with [[env_get]], so only programs that ran [[args_init]] (or [[args_init_main]]) see it.
- SHA-NI is in AMD Zen (2017 on) and Intel CPUs from Ice Lake / Goldmont on; many older Intel desktops lack it. [[cpu_has]] `CPU_SHA` tells.
- Switching while a context is half done is allowed: both routines keep the state in the same form.

## Under the hood
[[nk_sha256_impl]] stores the address of `sha_blocks_ni` or `sha_blocks_plain` in a pointer that every block goes through (`call [sha_blocks]`). At start the pointer holds a small routine that calls `nk_sha256_impl(SHA_AUTO)` and then jumps to the chosen one, so the decision costs nothing after the first block.

## See also
- [[sha256]], [[cpu_has]], [[CPU Feature Detection]]
- [[hash.inc]]
