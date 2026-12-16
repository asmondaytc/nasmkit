---
tags: [nasm, reference]
---
# NASM Syntax Basics

How a NASM source file is put together: the shape of a line, what counts as a name, which parts are case-sensitive, and the kinds of statement you can write. Everything here was checked with NASM 3.01.

## The four parts of a line

Every line has up to four parts, all optional:

```nasm
label:    instruction   operands        ; comment
```

| Part | Example | Notes |
|---|---|---|
| label | `loop_top:` | names the address of this line. The colon is optional but recommended (see [[#Labels without a colon]]) |
| instruction | `mov`, `db`, `rep movsb`, `times 3 nop` | a CPU instruction, a pseudo-instruction (`db`, `resb`, `equ`, `times`, `incbin`), or a prefix plus an instruction |
| operands | `eax, [rbx+8]` | separated by commas. Destination first (Intel order) |
| comment | `; why, not what` | from `;` to the end of the line |

Whitespace between parts is free: any number of spaces or tabs. A line may hold only a label, only a comment, or nothing.

A complete program showing each kind of line:

```nasm
; basics.asm - the parts of a NASM source line
%include "io.inc"                  ; preprocessor directive (starts with %)

section .rodata                    ; assembler directive
msg:    db "sum = "                ; label, pseudo-instruction, operand
msg_len equ $ - msg                ; constant: no colon needed, no storage

section .text
global _start
_start:
        mov     ebx, 40            ; instruction with two operands
        add     ebx, \
                2                  ; a backslash continues the line
        sys_write STDOUT, msg, msg_len   ; a nasmkit macro call
        print_udec rbx             ; rbx survives: io macros preserve it
        print_nl
        sys_exit 0
```
```text
sum = 42
```

Built with `nkbuild basics.asm` (see [[Building with nkbuild]]). [[sys_write]], [[print_udec]], [[print_nl]] and [[sys_exit]] are nasmkit macros; [[MOV]] and [[ADD]] are CPU instructions.

## Kinds of statement

| Kind | Starts with | Examples | Handled by |
|---|---|---|---|
| Preprocessor directive | `%` | `%include`, `%define`, `%macro`, `%if`, `%rep` | the preprocessor, before assembly |
| Macro call | the macro's name | `sys_write STDOUT, msg, 5`, `struc`, `section` | expanded by the preprocessor |
| Assembler directive | a directive name, or `[name ...]` | `section`, `bits`, `default`, `global`, `extern`, `align` | the assembler |
| Instruction | a mnemonic, optionally after prefixes | `mov`, `lock add`, `rep stosb` | encoded into machine code |
| Pseudo-instruction | `db`/`dw`/…, `resb`/…, `equ`, `times`, `incbin` | `msg: db "hi", 10` | the assembler, emits data or defines a value |

NASM works in two stages. The **preprocessor** reads the file, handles every `%` directive, expands macros and produces plain lines. The **assembler** then assembles those lines, in as many passes as it needs to settle every label address. You can see the first stage alone with `nasm -E` (see [[Listing Files and Preprocessor Output]]).

Several familiar directives (`section`, `global`, `extern`, `bits`, `default`, `align`, `struc`) are really standard macros that wrap a primitive `[directive]` form. That is why `section .data` also updates `__?SECT?__`. See [[Sections and Directives]].

## Comments

- `;` starts a comment that runs to the end of the line. It is ignored inside quoted strings: `db "a;b"` is three bytes.
- There is no block comment. To switch off a region, use conditional assembly:

```nasm
%if 0
    this text is never assembled, so it need not even be valid
%endif
```

## Line continuation

A backslash `\` as the **last character** of a line joins the next line to it:

```nasm
        add     ebx, \
                2
```

The listing shows the joined line as `add ebx,             2`.

> [!warning] A backslash at the end of a comment swallows the next line
> The join happens before comments are removed. This line and the `nop` after it become one comment, and the `nop` is never assembled:
> ```nasm
>     mov eax, 1      ; see C:\
>     nop
> ```
> The listing line reads `3 0000000D B801000000   mov eax, 1      ; see C:    nop`: there is no `nop` byte (90) in the output.

## Case sensitivity

| Thing | Case-sensitive? |
|---|---|
| Instruction mnemonics, register names, prefixes | no: `MOV EAX, 1` = `mov eax, 1` |
| Directives and pseudo-instructions | no: `SECTION`, `Db`, `TIMES` all work |
| Size keywords (`byte`, `qword`, `rel`, `strict`…) | no |
| Labels and `equ` constants | **yes**: `start` and `Start` are different symbols |
| Section names | yes: `.text` and `.TEXT` are different sections |
| `%define` and `%macro` names | yes; `%idefine` and `%imacro` make case-insensitive ones |
| Preprocessor directive names | no: `%DEFINE` works |

Convention in nasmkit: everything lower case except constants (`STDOUT`, `SYS_write`).

## Identifiers

A name (label, constant, macro) may contain letters, digits, `_`, `$`, `#`, `@`, `~`, `.` and `?`. The first character must be a letter, `_`, `.`, or `?`. (A leading `.` makes a local label; see [[Labels and Symbols]].)

Valid: `count`, `_start`, `msg_len`, `count.loop`, `?q`, `my$var#1@x~y?`.

### Reserved words as names

You cannot use a register, instruction or keyword as a label. `word: dw 1` fails:

```text
w.asm:1: error: label, instruction or prefix expected at start of line, found `word'
```

Prefix the name with `$` to force NASM to treat it as an identifier. The `$` is not part of the symbol:

```nasm
section .data
$word:  dw 1            ; symbol name is "word"
$rax:   dq 2            ; symbol name is "rax"
section .text
    mov ax, [$word]
```

`nm` shows the symbols as `word` and `rax`. Useful when linking with C code that has a variable named like a register; otherwise pick another name.

## Labels without a colon

A label may be written without a colon, but a word alone on a line is ambiguous: it could be a misspelled instruction. NASM warns:

```nasm
foo
```
```text
w.asm:1: warning: label `foo' alone on a line without a colon might be in error [-w+label-orphan]
```

Always write the colon on code labels. `equ` lines are the usual exception: `msg_len equ $ - msg` is unambiguous.

## Prefixes

Prefixes come before the mnemonic on the same line:

| Prefix | Effect | Notes |
|---|---|---|
| `rep`, `repe`/`repz`, `repne`/`repnz` | repeat a string instruction | see [[REP]], [[MOVS]], [[STOS]] |
| `lock` | atomic read-modify-write | see [[LOCK]]. On a non-lockable instruction NASM warns `instruction is not lockable [-w+prefix-lock-error]` |
| `o16`, `o32`, `o64` | force operand size | rarely needed; `o16 ret` in 64-bit code gives `invalid operand size prefix o16, must be o64 [-w+prefix-opsize]` |
| `a32`, `a64` | force address size | `a32 mov eax, [esi]` emits the `67h` prefix |
| `times N` | repeat the whole line N times | see [[Data Definition Pseudo-instructions#times]] |
| segment overrides `fs`, `gs` | write inside the brackets: `mov rax, [fs:0x28]` | `es`/`cs`/`ss`/`ds` are ignored by the CPU in 64-bit mode; NASM still emits the byte and warns `es segment override will be ignored in 64-bit mode [-w+prefix-seg]` |

```nasm
        rep movsb                  ; F3 A4
        lock add dword [rdi], 1    ; F0 83 07 01
        a32 mov eax, [esi]         ; 67 8B 06
        times 3 nop                ; 90 90 90
```

## Operands

| Operand kind | Examples | Note |
|---|---|---|
| register | `rax`, `eax`, `al`, `xmm0` | see [[Registers and Calling Conventions]] |
| immediate | `42`, `0x2A`, `'A'`, `msg_len`, `msg` (an address) | see [[Numbers Characters and Strings]], [[Expressions and Operators]] |
| memory | `[rbx]`, `[rbx + rcx*8 + 16]`, `qword [counter]` | always in square brackets. See [[Effective Addresses]] |

NASM never guesses that a bare name is memory. `mov rax, msg` loads the **address** of `msg`; `mov rax, [msg]` loads the **contents**. This is the biggest difference from MASM and GAS habits; see [[GAS vs NASM Syntax]].

### Always give a size when no register fixes it

When neither operand is a register, NASM 3.01 does **not** stop with "operation size not specified" as NASM 2 did. It picks a size silently, and the size it picks depends on the instruction:

```nasm
        mov [rax], 300      ; assembles as  mov byte [rax], 0x2c  (+ warning: byte exceeds bounds)
        inc [rax]           ; inc byte [rax]
        add [rax], 5        ; add word [rax], 5   (!)
```

This was observed with `nasm -f elf64 -w+all`: only the overflow produced a warning. [[Building with nkbuild#The size check|nkbuild]] warns about such lines (`memory operand has no size`), since NASM itself does not. Always write `byte`, `word`, `dword` or `qword`:

```nasm
        mov dword [rax], 300
        inc qword [counter]
```

nasmkit macros need the same: `sys_close qword [fd]`. See [[Operand Sizes and Zero Extension]].

## What NASM does not have

Coming from other assemblers, note what is absent:

- no `ptr` keyword (`dword ptr [x]` gives `` `ptr' is not a NASM keyword [-w+ptr] `` and then `` symbol `ptr' not defined ``)
- no `offset` keyword: a label is already its address
- no `assume`, no `proc`/`endp` (unless you `%use masm`), no automatic type of a variable: `x: dd 1` does not remember that `x` is a dword
- no `.if`/`.while` high-level constructs

## See also
- [[NASM Language Guide]]: the map of this section
- [[Labels and Symbols]]
- [[Effective Addresses]]
- [[Sections and Directives]]
- [[Sections and Data]]
- [[GAS vs NASM Syntax]]
