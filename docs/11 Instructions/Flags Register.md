---
tags: [instruction, concept]
---
# Flags Register

RFLAGS is a 64-bit register of single-bit flags. Arithmetic and logic instructions set the **status flags** to describe their result; conditional instructions ([[Jcc]], [[SETcc]], [[CMOVcc]], [[ADC]], …) read them. A few **control flags** change how the CPU behaves. You cannot name RFLAGS as an operand; you read and write it through flag-specific instructions or [[PUSHF]]/`popf`.

## The bits user code touches
| Bit | Flag | Name | Set to 1 when / means |
|---|---|---|---|
| 0 | **CF** | carry | unsigned overflow: a carry out of (add) or borrow into (sub) the top bit; the bit shifted/rotated out; "below" after `cmp` |
| 1 | – | (reserved) | always 1 |
| 2 | **PF** | parity | the **low byte** of the result has an even number of 1 bits |
| 4 | **AF** | auxiliary carry | carry/borrow between bits 3 and 4 (used only for BCD; no conditional jump reads it) |
| 6 | **ZF** | zero | the result is zero; also "equal" after `cmp` |
| 7 | **SF** | sign | the top bit of the result is 1 (negative as a signed number) |
| 8 | **TF** | trap | single-step: a debug trap (`SIGTRAP`) after every instruction |
| 9 | **IF** | interrupt enable | always 1 in user programs; you cannot change it |
| 10 | **DF** | direction | 0: string instructions go upward; 1: downward. Must be 0 at calls and returns (ABI) |
| 11 | **OF** | overflow | signed overflow: the result does not fit in the signed range of the operand size |
| 12–13 | IOPL | I/O privilege level | 0 for user programs; read-only to you |
| 14 | NT | nested task | unused in 64-bit mode |
| 16 | RF | resume | used by debuggers; reads as 0 in `pushf` |
| 18 | **AC** | alignment check | 1: misaligned memory accesses raise `SIGBUS` (Linux enables the check in CR0) |
| 21 | **ID** | CPUID available | can be toggled iff `cpuid` exists (always, on x86-64) |

Bits 17 (VM), 19 (VIF), 20 (VIP) and 22–63 are 0 or not visible to user programs.

The six arithmetic **status flags** are CF, PF, AF, ZF, SF, OF. The **control flags** you may change are DF ([[CLD]]/`std`), TF and AC (via `popf`). The **system flags** (IF, IOPL, VM, …) belong to the kernel.

## How the flags are set
| Instruction group | CF | OF | SF, ZF, PF | AF |
|---|---|---|---|---|
| `add`, `sub`, `cmp`, `neg`, `adc`, `sbb`, `xadd`, `cmpxchg` | set | set | set | set |
| `inc`, `dec` | **unchanged** | set | set | set |
| `and`, `or`, `xor`, `test` | **0** | **0** | set | undefined |
| `shl`, `shr`, `sar` (count ≠ 0) | last bit shifted out | defined for count 1 only | set | undefined |
| `rol`, `ror`, `rcl`, `rcr` | bit rotated into CF | defined for count 1 only | **unchanged** | unchanged |
| `mul`, `imul` | 1 if the high half is significant | = CF | undefined | undefined |
| `div`, `idiv` | undefined | undefined | undefined | undefined |
| `bt`, `bts`, `btr`, `btc` | the tested bit | undefined | undefined (ZF unchanged) | undefined |
| `popcnt` | 0 | 0 | ZF = source was 0; SF, PF 0 | 0 |
| `lzcnt`, `tzcnt` | 1 if the source was 0 | undefined | ZF = result is 0; SF, PF undefined | undefined |
| `not`, `mov`, `lea`, `push`, `pop`, `xchg`, `cmovcc`, `setcc`, `jmp`, `call`, `ret`, `loop`, `bswap`, `movzx`/`movsx` | – | – | – | – |
| `clc`/`stc`/`cmc` | 0 / 1 / inverted | – | – | – |
| `comisd`, `ucomisd` | ZF, PF, CF from the comparison; OF, SF, AF = 0 | | | |

"Undefined" means the CPU writes *something*; do not rely on it. A shift or rotate by a count of 0 changes no flags at all. The individual notes ([[ADD]], [[SHL]], [[MUL]], …) give the exact rules.

**Carry vs overflow** is the key distinction: the CPU does not know whether your numbers are signed. It computes both. CF reports overflow **if the operands were unsigned**, OF **if they were signed**. Pick the matching conditions: `jb`/`ja`/`jc` for unsigned, `jl`/`jg`/`jo` for signed. See [[Condition Codes]].

## Seeing the flags
Push them and print them. This program shows the status flags after a few operations:

```nasm
; flags.asm - show which status flags an instruction sets
%include "io.inc"

section .text

; show_flags "label": print the label and the names of the set flags.
; Saves the flags first, so it works right after any instruction.
%macro show_flags 1
    pushfq
    pop rbx                     ; rbx = RFLAGS (rbx survives the print macros)
    print_lit %1
    call print_flags
%endmacro

global _start
_start:
    mov eax, 5
    cmp eax, 7                  ; 5 - 7
    show_flags "cmp 5, 7       "

    mov eax, 7
    cmp eax, 7                  ; 7 - 7 = 0
    show_flags "cmp 7, 7       "

    mov al, 0x7f
    add al, 1                   ; 127 + 1 overflows a signed byte
    show_flags "add 0x7f+1 (8b)"

    mov al, 0xff
    add al, 1                   ; 255 + 1 overflows an unsigned byte
    show_flags "add 0xff+1 (8b)"

    mov eax, 1
    test eax, eax               ; test clears CF and OF
    show_flags "test 1, 1      "
    sys_exit 0

; print_flags: rbx = RFLAGS; prints e.g. "CF PF SF" and a newline
print_flags:
    bt rbx, 0
    jnc .1
    print_lit " CF"
.1: bt rbx, 2
    jnc .2
    print_lit " PF"
.2: bt rbx, 4
    jnc .3
    print_lit " AF"
.3: bt rbx, 6
    jnc .4
    print_lit " ZF"
.4: bt rbx, 7
    jnc .5
    print_lit " SF"
.5: bt rbx, 11
    jnc .6
    print_lit " OF"
.6: print_nl
    ret
```
```text
cmp 5, 7        CF AF SF
cmp 7, 7        PF ZF
add 0x7f+1 (8b) AF SF OF
add 0xff+1 (8b) CF PF AF ZF
test 1, 1
```
Read the lines: 5 − 7 borrows (CF: 5 is below 7 unsigned) and is negative (SF), with no signed overflow (OF clear, so SF ≠ OF means "less" signed). 0x7F + 1 = 0x80 is −128 as a signed byte: OF. 0xFF + 1 = 0x100 does not fit a byte: CF, and the byte result is 0: ZF.

Raw value: `pushfq` / `pop rax` after `cmp 5, 7` gives `0x293` on this machine: CF (1) + bit 1 (2) + AF (0x10) + SF (0x80) + IF (0x200).

In gdb, `info registers eflags` prints the set flags by name: `eflags 0x293 [ CF AF SF IF ]`. See [[Debugging with edb and gdb]].

## Reading and writing flags
| To | Use |
|---|---|
| branch on flags | [[Jcc]] |
| get one condition as 0/1 | [[SETcc]] |
| select a value | [[CMOVcc]] |
| feed CF into arithmetic | [[ADC]], [[SBB]], [[RCL]], [[RCR]] |
| copy a bit into CF | [[BT]] |
| set/clear CF | [[CLC]] (`stc`, `cmc`) |
| set/clear DF | [[CLD]] (`std`) |
| SF, ZF, AF, PF, CF to/from `ah` | [[LAHF]] (`sahf`) |
| everything | [[PUSHF]] (`popf`) |

## Notes
- **Flags are short-lived.** Almost every arithmetic instruction overwrites them, and so does every nasmkit `print_*`/`sys_*` macro (they call functions and the kernel). Test flags immediately after the instruction that set them, or save them with `setcc`.
- **`inc`/`dec` keep CF**, which matters in multi-word loops (see [[LOOP]]), and on old Intel cores caused a partial-flags stall; on current cores it is harmless.
- **PF looks only at the low 8 bits** of the result, whatever the operand size. Its main use today is detecting unordered (NaN) floating-point compares after [[COMISD]] (`jp`).
- **AF** exists for BCD arithmetic (`daa` etc., invalid in 64-bit mode). Nothing branches on it.
- **TF and AC** can be set by user code with `popf`; see [[PUSHF]] for the `SIGTRAP` and `SIGBUS` they cause.

## See also
- [[Condition Codes]]
- [[CMP]], [[TEST]]
- [[PUSHF]], [[LAHF]], [[CLC]], [[CLD]]
- [[x86-64 Instruction Set]]
