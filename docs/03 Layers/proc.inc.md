---
tags: [layer]
---
# proc.inc

Functions with named arguments and local variables, and structured control flow: `.if`/`.elseif`/`.else`, `.while`, `.repeat`/`.until`, `.break`, `.continue`. This is the layer that makes programs of more than a page practical, in the spirit of TASM's and MASM's high-level directives. Every macro turns into ordinary instructions you can read in the disassembly: `push rbp`, `cmp`, `jge`, `call`.

```nasm
%include "proc.inc"
```

It includes [[ccall.inc]] (and so [[syscalls.inc]]) and [[io.inc]], so [[jerr]], [[or_die]], [[fail]], [[quit]] and [[strlen]] are available with `proc.inc` alone. It needs no library and works in `_start` programs and in `main` programs alike.

## Macros

| Macro | What it does |
|---|---|
| [[proc]] `NAME, args...` | start a function; up to 6 named arguments from `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` |
| [[uses]] `REG, ...` | save callee-saved registers the function changes |
| [[local]] `NAME, NAME:BYTES, ...` | named stack variables and buffers (`st:Stat_size`: a struct) |
| [[return]] `[VALUE]` | leave the function, `rax` = VALUE |
| [[endproc]] | end of the function |
| [[invoke]] `FUNC, args...` | call a proc or any C function (same as [[ccall]]) |
| [[if\|.if]] `COND` | start a conditional block |
| [[elseif\|.elseif]] `COND` | another condition in the block |
| [[else\|.else]] | the block when no condition held |
| [[endif\|.endif]] | end of the block |
| [[while\|.while]] `COND` / [[endw\|.endw]] | loop, test at the top |
| [[repeat\|.repeat]] / [[until\|.until]] `COND` | loop, test at the bottom |
| [[break\|.break]] `[COND]` | leave the innermost loop |
| [[continue\|.continue]] `[COND]` | next pass of the innermost loop |

Conditions (`COND`) are described in full in [[if|.if]]: `LEFT OP RIGHT` with spaces around the operator; `== !=`; **signed** `< <= > >=`; **unsigned** `u< u<= u> u>=`; **doubles** `f< f<= f> f>= f== f!=` (left side an `xmm` register, NaN handled as in C); flag names (`zero`, `!carry`…); a single operand (true if non-zero); parts joined with `&&` or with `||`.

## A complete program

```nasm
; digits.asm - .repeat/.until: count the decimal digits of a number
%include "proc.inc"
%include "io.inc"

section .text
global _start

proc count_digits, value
    mov rax, [value]
    xor ecx, ecx                ; digit count
    mov r8, 10
    .repeat                     ; at least one digit, even for 0
        xor edx, edx
        div r8
        inc rcx
    .until rax == 0
    return rcx
endproc

proc show, value
    uses rbx                    ; rbx is changed below: must be saved
    invoke count_digits, [value]
    mov rbx, rax                ; print_* clobber rax
    print_udec qword [value]
    print_lit " has "
    print_udec rbx
    print_lit " digit(s)", 10
endproc

_start:
    invoke show, 0
    invoke show, 7
    invoke show, 1234567
    sys_exit 0
```
```text
0 has 1 digit(s)
7 has 1 digit(s)
1234567 has 7 digit(s)
```

## Pitfalls

- **Argument and local names are text macros.** Inside a proc, `count` is replaced by `rbp - 16` wherever it appears. A register name (`proc f, rax`, `local ecx`) stops the build with `... is a register name: pick another name`; so does an instruction name that the structured macros write (`cmp`, `test` ...), and an argument named like an operand size (`proc f, byte`: `... is an operand size word`, because every `byte [...]` in the proc would break). A name that is already a `%define` is not detected: avoid it, or everything that mentions it changes inside the proc. The names are removed at [[endproc]], so a global label with the same name is visible again after the proc.
- **Print macros and calls change `rax`.** `print_lit` is a `write` system call: afterwards `rax` holds the byte count. So `.if rax` or `.while rcx < 10` right after printing tests the wrong thing. Keep values that must survive in `rbx`, `r12`–`r15` (declared with [[uses]]) or in [[local]] variables. See [[Clobbered Registers]].
- **A proc that changes `rbx`, `r12`–`r15` must list them in [[uses]].** Otherwise it breaks its *caller*, which expects those registers unchanged after [[invoke]] (a loop counter in `rbx` suddenly changes; C code calling the proc can crash).
- **Signed versus unsigned.** `<` treats `-1` as less than `1`; `u<` treats it as the largest number. Use `u`-operators for sizes, counts, addresses and bytes.
- **Double comparisons need an `xmm` register on the left** (`.if xmm0 f< qword [x]`); there is no immediate form, so keep constants in memory. The `xmm` registers are not preserved by library calls or C functions: reload doubles after a [[print]] or [[invoke]].
- **Memory on the left of a condition needs a size** (`qword [count]`), and operators need spaces (`rax > 10`). Both are checked.
- **[[break|.break]] and [[continue|.continue]] act on the innermost loop**, even from inside `.if` blocks. There is no labelled break.
- **No nested procs.** One [[proc]] … [[endproc]] at a time.
- **Structural mistakes stop the build at once** with one message (NASM `%fatal`): `.endif without a matching .if`, `unclosed .while before endproc`, `proc inside a proc`, `local outside a proc`, and so on. The full list with fixes is in [[Troubleshooting#proc and control-flow errors]].
- **Registers vs frame variables.** `[count]` is memory: every use is a load or store. In a hot inner loop, copy it into a register first, and write it back after.

## Under the hood

- [[proc]] emits the label, `push rbp`, `mov rbp, rsp`, `sub rsp, FRAME` and stores the argument registers at `[rbp-8]`, `[rbp-16]`, …; [[endproc]] emits `pop` for the [[uses]] registers, `leave`, `ret`, and fixes `FRAME`.
- `.if` blocks use NASM's context stack (`%push`/`%pop`) to pair `.if` with `.endif` and to name their labels (`..@12.end`). Loops get file-wide numbers (`..@nkloop3_end`) so `.break` can find the innermost loop through any number of `.if` blocks. Labels starting with `..@` never disturb your `.local` labels. See [[Context Stack]].
- Double conditions become `ucomisd` plus one or two jumps; the extra `jp` makes a NaN count as false (true for `f!=`), as in C.
- Conditions are parsed as text by the preprocessor (`%defstr`, `%substr`, `%deftok`), which is why operators need spaces around them.

## See also
- [[Recipe - Structured Programs with proc]]: the same program plain and structured
- [[ccall.inc]]: [[cfunc]] / [[cret]], a simpler fixed prologue
- [[Registers and Calling Conventions]], [[Stack Alignment]]
- [[Condition Codes]]: what the operators turn into
