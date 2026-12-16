---
tags: [instruction, group/string, prefix]
aliases: [REPE, REPZ, REPNE, REPNZ]
---
# REP

Repeat prefixes for the string instructions. `rep` repeats [[MOVS]], [[STOS]] (and [[LODS]], uselessly) `rcx` times. `repe`/`repz` and `repne`/`repnz` repeat [[CMPS]] and [[SCAS]] while the elements are equal / not equal, up to `rcx` times.

**Forms:** `rep` (`F3`) · `repe` = `repz` (`F3`) · `repne` = `repnz` (`F2`) · **Extension:** base

| Prefix | With | Repeats while | Typical use |
|---|---|---|---|
| `rep` | `movsb/w/d/q` | `rcx` != 0 | `memcpy` |
| `rep` | `stosb/w/d/q` | `rcx` != 0 | `memset` |
| `repe` / `repz` | `cmpsb/w/d/q` | `rcx` != 0 and elements equal (ZF = 1) | `memcmp` |
| `repne` / `repnz` | `scasb/w/d/q` | `rcx` != 0 and no match yet (ZF = 0) | `memchr`, `strlen` |
| `repe` / `repz` | `scasb/w/d/q` | `rcx` != 0 and element == accumulator | skip a run of one byte value |
| `repne` / `repnz` | `cmpsb/w/d/q` | `rcx` != 0 and elements differ | find the first equal pair |

`rep` and `repe` are the same byte (`F3`); the instruction decides whether ZF is checked.

## Operation
```text
while rcx != 0:
    execute the string instruction once (moves rsi/rdi by ±size)
    rcx = rcx - 1
    if prefix is repe  and instruction is cmps/scas and ZF == 0: stop
    if prefix is repne and instruction is cmps/scas and ZF == 1: stop
```
The count register is `rcx` (or `ecx` with an `a32` prefix). The check of `rcx` happens **before** each iteration, so `rcx` = 0 at the start does nothing at all.

## Termination
After `repe cmps` / `repne scas` there are two reasons to stop, and you must check **ZF**, not `rcx`:

| State after | Meaning |
|---|---|
| `repne scasb`, ZF = 1 | found; `rdi` points one past the match; `rcx` = remaining count (may be 0 if the match was the last element) |
| `repne scasb`, ZF = 0 | not found in `rcx` elements |
| `repe cmpsb`, ZF = 1 | all `rcx` pairs were equal |
| `repe cmpsb`, ZF = 0 | difference; `rsi`/`rdi` point one past the first differing pair |

If `rcx` was 0 to begin with, nothing executes and **the flags are not changed** (checked on this machine: a CF set by `stc` before `repe cmpsb` with `rcx` = 0 is still set afterwards). Treat a zero length separately.

## Flags
`rep movs`/`rep stos`: not affected. `repe`/`repne` with `cmps`/`scas`: set by the last comparison performed.

## Examples
```nasm
; strops.asm - memcpy, memset, strlen and memcmp with rep-prefixed string instructions
%include "io.inc"

section .data
src:    db "hello world", 0
dst:    times 16 db '.'
a1:     db "abcdef"
a2:     db "abcxef"

section .text
global _start
_start:
    ; memcpy(dst, src, 5)
    lea rsi, [src]
    lea rdi, [dst]
    mov ecx, 5
    rep movsb                   ; rcx = 0, rsi/rdi advanced by 5
    sys_write STDOUT, dst, 16
    print_nl

    ; memset(dst + 5, '!', 3)
    lea rdi, [dst+5]
    mov al, '!'
    mov ecx, 3
    rep stosb
    sys_write STDOUT, dst, 16
    print_nl

    ; strlen(src): scan for the 0 byte
    lea rdi, [src]
    xor eax, eax                ; al = byte to find
    mov rcx, -1                 ; "unlimited" count
    repne scasb                 ; stops after the 0 byte
    not rcx                     ; rcx = -1 - (len+1)  ->  not = len + 1
    dec rcx
    mov rbx, rcx
    print_lit "strlen: "
    print_udec rbx
    print_nl

    ; memcmp(a1, a2, 6): index of the first difference
    lea rsi, [a1]
    lea rdi, [a2]
    mov ecx, 6
    repe cmpsb                  ; stops after the first unequal pair
    je  .same                   ; ZF = 1: all equal
    lea rbx, [rsi-1]            ; rsi is one past the mismatch
    lea rax, [a1]
    sub rbx, rax
    print_lit "first difference at index "
    print_udec rbx
    print_nl
    sys_exit 0
.same:
    print_lit "equal", 10
    sys_exit 0
```
```text
hello...........
hello!!!........
strlen: 11
first difference at index 3
```

## Fast strings
Modern CPUs implement `rep movsb` and `rep stosb` with a microcoded fast path that moves whole cache lines at a time once the count is large enough. CPUID reports two related features:

| Feature | CPUID | Meaning |
|---|---|---|
| ERMS (Enhanced REP MOVSB/STOSB) | leaf 7, EBX bit 9 | `rep movsb`/`rep stosb` are the recommended way to copy/fill; byte granularity costs nothing extra |
| FSRM (Fast Short REP MOV) | leaf 7, EDX bit 4 | short copies (under ~128 bytes) are fast too, not only long ones |

This Ryzen 5 5600X has both (`erms` and `fsrm` in `/proc/cpuinfo`). Measured here, copying 64 KiB 10 000 times: `rep movsb` took about 42–47 million TSC ticks, a simple byte loop (`mov al,[rsi]` / `mov [rdi],al` / `inc` / `inc` / `dec` / `jnz`) about 690 million: roughly 15 times slower.

Conditions for the fast path (Intel and AMD optimisation guides): DF = 0 (forward), and it helps when source and destination are well aligned. There is a start-up cost of some tens of cycles, which is why libc still uses vector loops for small and medium sizes on some CPUs. `repe cmps` and `repne scas` have **no** fast path.

## Notes
- **Wrong prefix, no error.** `rep` on an instruction that is not a string instruction (`rep add eax, ebx`) is accepted by NASM and ignored by the CPU (`F3` is reused as a mandatory prefix by other instructions, for example `pause` = `F3 90`, `tzcnt` = `F3 0F BC`). Do not put `rep` where it does not belong.
- `rep` with `lods` loads `rcx` elements into the accumulator and keeps only the last one.
- **Interrupts.** A long `rep movs` can be interrupted and resumed; `rsi`, `rdi` and `rcx` always reflect how far it got. Signals therefore never see a half-updated set of registers.
- All the string instructions use `rsi`, `rdi` and `rcx`, which are also C argument registers. Save what you need first. See [[Registers and Calling Conventions]].
- Set up DF = 0 (it already is, by ABI) — see [[CLD]].

## See also
- [[MOVS]], [[STOS]], [[LODS]], [[CMPS]], [[SCAS]]
- [[CLD]]: direction
- [[LOOP]], [[JRCXZ]]: other `rcx`-counted instructions
- [[Instruction Performance Basics]]
- [[Strings - Length vs NUL-terminated]]
