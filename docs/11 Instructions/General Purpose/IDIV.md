---
tags: [instruction, group/arithmetic]
---
# IDIV

Signed divide. Same register layout as [[DIV]]: divides the double-width dividend in `rdx:rax` (or `edx:eax`, `dx:ax`, `ax`) by the operand; quotient in `rax`, remainder in `rdx`. Rounds toward zero, like C.

**Forms:** `idiv r/m8` · `idiv r/m16` · `idiv r/m32` · `idiv r/m64` · no immediate form · **Extension:** base

## Operation
| Operand size | Dividend | Quotient | Remainder | Set up the dividend with |
|---|---|---|---|---|
| 8 | `ax` | `al` | `ah` | `cbw` (sign-extend `al` into `ax`) |
| 16 | `dx:ax` | `ax` | `dx` | `cwd` |
| 32 | `edx:eax` | `eax` | `edx` | `cdq` |
| 64 | `rdx:rax` | `rax` | `rdx` | `cqo` |

```text
64-bit:
if SRC == 0: raise #DE
Q := (rdx:rax) / SRC      ; signed, truncated toward zero
R := (rdx:rax) - Q*SRC    ; remainder has the sign of the dividend (or is 0)
if Q does not fit in a signed 64-bit register: raise #DE
rax := Q ; rdx := R
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| undefined | undefined | undefined | undefined | undefined | undefined |

## Exceptions
**#DE → `SIGFPE`** when the divisor is 0, or when the quotient does not fit. The second case has one famous instance: `INT64_MIN / -1` (the answer 2^63 is one too big). This program dies:
```nasm
%include "io.inc"

section .text
global _start
_start:
    mov rax, 0x8000000000000000   ; INT64_MIN
    cqo
    mov rcx, -1
    idiv rcx              ; quotient 2^63 does not fit: #DE -> SIGFPE
    print_sdec rax
    print_nl
    sys_exit 0
```
```text
$ ./build/idivmin; echo "exit status: $?"
Floating point exception   ./build/idivmin
exit status: 136
```
See [[DIV]] for the divide-by-zero case under gdb.

## Examples
```nasm
    mov rax, -7
    cqo                       ; rdx:rax = -7 (rdx = 0xffffffffffffffff)
    mov rcx, 2
    idiv rcx                  ; rax = -3, rdx = -1   (C: -7 / 2 == -3, -7 % 2 == -1)

    mov rax, 7
    cqo
    mov rcx, -2
    idiv rcx                  ; rax = -3, rdx = 1

    mov rax, -7
    cqo
    mov rcx, 3
    idiv rcx                  ; rax = -2, rdx = -1

    mov eax, -7
    cdq                       ; 32-bit version: edx:eax
    mov ecx, 2
    idiv ecx                  ; eax = -3, edx = -1 (upper halves of rax/rdx cleared)
```
The complete program in [[DIV]] prints `-3 remainder -1` for the first case.

## Notes
- **Sign-extend, do not zero.** `xor edx, edx` before `idiv` is a bug for negative dividends: -7 becomes 2^64 - 7. Use [[CQO]] (64-bit), `cdq` (32-bit), `cwd` (16-bit), or `cbw` (8-bit).
- **Rounding:** `idiv` truncates toward zero, as C does. An arithmetic right shift ([[SAR]]) rounds toward minus infinity, so `sar rax, 1` on -7 gives -4, not -3. See [[SAR]] for the fix-up compilers use.
- **Remainder sign:** the remainder has the sign of the dividend, like C's `%`. For a "mathematical" modulo (always ≥ 0), add the divisor when the remainder is negative.
- Slow (tens of cycles), like [[DIV]]. Divide by constants with multiplication or shifts when it matters.
- In C: `q = a / b; r = a % b;` on signed types; both come from one `idiv`.

## See also
- [[DIV]], [[CQO]], [[CDQE]], [[IMUL]], [[SAR]]
- [[print_sdec]]
