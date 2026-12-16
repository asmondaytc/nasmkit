---
tags: [instruction, group/arithmetic]
---
# DIV

Unsigned divide. Divides a **double-width** dividend held in `rdx:rax` (or `edx:eax`, `dx:ax`, `ax`) by the operand, giving the quotient and the remainder at once.

**Forms:** `div r/m8` · `div r/m16` · `div r/m32` · `div r/m64` · no immediate form · **Extension:** base

## Operation
| Operand size | Dividend | Quotient | Remainder |
|---|---|---|---|
| 8 | `ax` | `al` | `ah` |
| 16 | `dx:ax` | `ax` | `dx` |
| 32 | `edx:eax` | `eax` | `edx` (upper halves of `rax`, `rdx` cleared) |
| 64 | `rdx:rax` (128 bits) | `rax` | `rdx` |

```text
64-bit:
if SRC == 0: raise #DE                            ; divide error
TEMP := (rdx:rax) / SRC                           ; unsigned, rounds toward zero
REM  := (rdx:rax) mod SRC                         ; both from the original rdx:rax
if TEMP > 0xffffffffffffffff: raise #DE           ; quotient does not fit = rdx >= SRC
rax := TEMP
rdx := REM
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| undefined | undefined | undefined | undefined | undefined | undefined |

## Exceptions
**#DE (divide error)** when the divisor is 0 **or** the quotient does not fit in the destination. Linux delivers it to the program as **`SIGFPE`** ("Floating point exception", although no floating point is involved). Unless you install a handler, the program dies, and the shell reports exit status 136 (128 + signal 8).

## Examples
```nasm
%include "io.inc"

section .text
global _start
_start:
    ; unsigned: 100 / 7
    mov eax, 100
    xor edx, edx          ; high half of the dividend must be 0
    mov ecx, 7
    div rcx               ; rax = quotient, rdx = remainder
    mov rbx, rdx          ; print_udec clobbers rdx: keep the remainder in rbx
    print_udec rax
    print_lit " remainder "
    print_udec rbx
    print_nl

    ; signed: -7 / 2 truncates toward zero, like C
    mov rax, -7
    cqo                   ; rdx = sign of rax (all ones)
    mov ecx, 2
    idiv rcx              ; rax = -3, rdx = -1
    mov rbx, rdx
    print_sdec rax
    print_lit " remainder "
    print_sdec rbx
    print_nl
    sys_exit 0
```
```text
14 remainder 2
-3 remainder -1
```

### Dividing by zero, for real
```nasm
%include "io.inc"

section .text
global _start
_start:
    mov eax, 100
    xor edx, edx          ; rdx:rax = 100
    xor ecx, ecx          ; divisor 0
    div rcx               ; #DE -> SIGFPE
    print_udec rax        ; never reached
    print_nl
    sys_exit 0
```
Run from bash (the wording of the message varies between shells; the exit status does not):
```text
$ ./build/divzero; echo "exit status: $?"
Floating point exception   ./build/divzero
exit status: 136
```
Under gdb (`gdb -q -batch -ex run -ex 'info registers rax rcx rdx' build/divzero`, path shortened) you see the faulting line:
```text
Program received signal SIGFPE, Arithmetic exception.
_start () at divzero.asm:9
9	    div rcx               ; #DE -> SIGFPE
rax            0x64                100
rcx            0x0                 0
rdx            0x0                 0
```

### Forgetting to clear rdx
`div rcx` divides the 128-bit number `rdx:rax`, not `rax`. Whatever is left in `rdx` becomes the high half:
```nasm
%include "io.inc"

section .text
global _start
_start:
    mov rdx, 1            ; leftover value in rdx (forgot xor edx, edx)
    mov eax, 100
    mov ecx, 7
    div rcx               ; divides 2^64 + 100, not 100
    print_udec rax
    print_nl
    sys_exit 0
```
```text
2635249153387078816
```
That is (2^64 + 100) / 7: a silently wrong answer. With `mov rdx, 7` (any value ≥ the divisor) the quotient no longer fits in 64 bits and the same program dies with SIGFPE (exit status 136). Both runs checked on this machine.

## Notes
- **Always set up `rdx` before `div`:** `xor edx, edx` for unsigned division (this zeroes all of `rdx`), [[CQO]] before [[IDIV]] for signed division.
- **`div` clobbers `rdx`** with the remainder (and the 8-bit form writes `ah`). Save anything you need from `rdx` first.
- **Slow.** A 64-bit `div` takes tens of cycles (roughly 10–20 on Zen 3 / Ice Lake and newer, up to about 90 on older Intel cores). For powers of two use `shr` (quotient) and `and` (remainder): `x / 8` = `shr x, 3`, `x % 8` = `and x, 7`. For other constants compilers multiply by a "magic" reciprocal with [[MUL]] and shift. See [[Instruction Performance Basics]].
- Prefer the 32-bit form (`div ecx`, with `edx:eax`) when the values fit: it is faster on older CPUs.
- nasmkit's `nk_fput_udec` (behind [[print_udec]] and [[print_sdec]]) converts numbers to decimal with repeated `div` by 10.
- In C: `q = a / b; r = a % b;` for unsigned types compiles to one `div`. C makes division by zero undefined; on x86-64 Linux the result is this `SIGFPE`.

## See also
- [[IDIV]], [[MUL]], [[CQO]], [[SHR]], [[AND]]
- [[Debugging with edb and gdb]], [[Process and Signal Constants]]
