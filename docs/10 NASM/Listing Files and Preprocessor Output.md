---
tags: [nasm, reference, tools]
---
# Listing Files and Preprocessor Output

Two views of what NASM did with your source: a **listing** (`-l`) shows every line next to its address and the bytes it produced; **preprocessor output** (`-E`) shows the source after all macros, includes and conditionals have been expanded, before assembly. Both are the fastest way to answer "what did this macro turn into?" and "why is this instruction that long?".

## Making a listing

```sh
nasm -f elf64 -I ~/nasmkit/include/ -l lst.lst lst.asm -o /dev/null
```

`-o /dev/null` throws the object away when you only want the listing. Use the same `-I` options as nkbuild so the includes are found ([[NASM Command Line]]).

The program used on this page:

```nasm
; lst.asm - a small program to look at in a listing
%include "syscalls.inc"

%macro twice 1
  add %1, %1
%endmacro

section .data
count:  dd 5
msg:    db "hi", 10
pad:    times 4 db 0

section .bss
buf:    resb 64

section .text
global _start
_start:
        mov     eax, [count]
        twice   eax
        lea     rsi, [msg]
        sys_write STDOUT, msg, 3
        sys_exit 0
```
```text
hi
```

## Reading a listing

The listing of the program's own lines (the included `syscalls.inc` is listed too, marked `<1>`, and is left out here):

```text
     8                                  section .data
     9 00000000 05000000                count:  dd 5
    10 00000004 68690A                  msg:    db "hi", 10
    11 00000007 00<rep 4h>              pad:    times 4 db 0
    12
    13                                  section .bss
    14 00000000 <res 40h>               buf:    resb 64
    15
    16                                  section .text
    17                                  global _start
    18                                  _start:
    19 00000000 8B05(00000000)                  mov     eax, [count]
    20                                          twice   eax
     5 00000006 01C0                <1>  add %1, %1
    21 00000008 488D35(04000000)                lea     rsi, [msg]
    22 0000000F 6A0168[04000000]6A-             sys_write STDOUT, msg, 3
    22 00000017 035A5E5FB801000000-
    22 00000020 0F05
    23 00000022 6A005FB8E70000000F-             sys_exit 0
    23 0000002B 05
```

| Column / mark | Meaning |
|---|---|
| first number | line number in the file the line came from (`5` for the line inside the `twice` macro) |
| 8 hex digits | offset in the current **section** (each section starts at 0), not a final address |
| hex bytes | the bytes emitted, in memory order: `05000000` is the dword 5 little-endian |
| `-` at the end | the bytes continue on the next line |
| `(00000000)` | a **relative** relocation (RIP-relative or call/jump to another section): the linker fills it in |
| `[04000000]` | an **absolute** relocation: the value shown is the offset in its section (`msg` is at 4 in `.data`) |
| `<rep 4h>` | the bytes before it repeated 4 times (`times`) |
| `<res 40h>` | 0x40 bytes reserved (`resb`), no file contents |
| `??` | an uninitialised item (`resb 1`, `db ?`) |
| `<bin Ah>` | 10 bytes from `incbin` |
| `<1>`, `<2>` … | the line came from a macro expansion or include, at this nesting depth |
| `******************  warning: …` | a warning or error attached to the line above |

Reading it back: `mov eax, [count]` is `8B 05` + a 4-byte RIP-relative displacement (because of `default rel`; see [[Effective Addresses#default rel]]); `lea rsi, [msg]` is `48 8D 35` + displacement 4 (the offset of `msg`); `sys_write` became `push 1` (`6A 01`), `push msg` (`68` + absolute address), `push 3`, three pops and `mov eax, 1` / `syscall`. That is the expansion described in [[sys_write#Under the hood]].

### Why nasmkit macros show as one line

`sys_write` is defined with `.nolist`, so its expansion is not listed: the listing shows only the call line with all the bytes. `twice` has no `.nolist`, so its body appears as a `<1>` line. See [[Debug Info and .nolist Macros]].

## Listing options: -L

| Flag | Adds |
|---|---|
| `-Lm` | a line showing each macro call with its arguments |
| `-Lf` | ignore `.nolist`: list the expansion of every macro |
| `-LF` | ignore `[list -]` directives |
| `-Le` | the preprocessed text of each line |
| `-Ls` | every single-line macro definition |
| `-Lb` | the built-in standard macros and `%use` packages |
| `-Ld` | byte and repeat counts in decimal instead of hex |
| `-Lp` | write a listing after every pass (for debugging errors) |
| `-Lw` | flush after every line (slow) |
| `-L+` | all of the above except `w` |

With `-Lm`:

```text
    20                                          twice   eax
    20                                   ;;; [macro] twice {eax}
     5 00000006 01C0                <1>  add %1, %1
```

With `-Lf`, the `sys_write` line unfolds into the nested macros nasmkit uses (`sys`, `__nk_load_sys`, `__nk_push_arg`, …). The first column is the line number in `syscalls.inc`:

```text
    22                                          sys_write STDOUT, msg, 3
   522                              <1>  sys SYS_write, %1, %2, %3
   510                              <2>  %if %0 > 1
   511                              <2>  __nk_load_sys %2:-1
   457                              <3>  %rep %0
   458                              <3>  __nk_push_arg %1
   ...
```

`%pragma list options +m` turns options on from inside the source. `[list -]` and `[list +]` switch listing off and on for a region.

`nasm -f elf64 -Lbs -l e.lst e.asm` on a one-line file produces the whole NASM 3.01 standard macro set; it is how the tables in [[Standard Macros and Predefined Symbols]] were made.

## Preprocessor output: -E

```sh
nasm -E -I ~/nasmkit/include/ lst.asm > lst.i      # or: -o lst.i
```

The part for the program's own lines:

```nasm
%line 8+1 lst.asm
[section .data]
count: dd 5
msg: db "hi", 10
pad: times 4 db 0

[section .bss]
buf: resb 64

[section .text]
[global _start]
_start:
 mov eax, [count]
%line 5+1 lst.asm
 add eax, eax
%line 21+1 lst.asm
 lea rsi, [msg]

%line 22+0 lst.asm

 push 1


 push msg


 push 3
 pop rdx
 pop rsi
 pop rdi
 mov eax, 1
 syscall
%line 23+1 lst.asm

%line 23+0 lst.asm

 push 0
 pop rdi
 mov eax, 231
 syscall
```

What to notice:

- Directives are in their primitive forms: `section .data` became `[section .data]`, `global` became `[global _start]` ([[Sections and Directives#Primitive and macro forms]]).
- Macro parameters are substituted: `add eax, eax`, `push msg`.
- Constants are replaced: `SYS_write` is `1`, `SYS_exit_group` is `231` ([[sys_exit]] uses exit_group).
- `%line N+M file` lines record where the following lines came from, for error messages and debug info. `+1` means "the next lines are N, N+1, N+2…"; `+0` means "all of the next lines are line N". A `.nolist` macro produces `+0` (everything maps to the call line 22); `twice` produces `%line 5+1` (its body is line 5 of the file).
- Blank lines are where `%if`, `%rep`, `%define` and comments were.

The output can be assembled again with `nasm -f elf64 lst.i`. `-E` sets `__?PASS?__` to 3. With `-E`, `%warning` and `%error` messages still appear on stderr.

### When to use which

| Question | Tool |
|---|---|
| What does this macro call expand to? | `-E`, then search for the call's line |
| How many bytes is this instruction, and which encoding did NASM pick? | `-l` |
| Which relocations will the linker see? | `-l` (`( )` and `[ ]`), or `objdump -dr` |
| Why does `%if` take the wrong branch? | `-E` with a `%warning` showing the values |
| What does a NASM standard macro really do? | `-Lb` |

`objdump -d -M intel build/prog` shows the final, linked code; see [[GAS vs NASM Syntax#Reading compiler and objdump output]].

## See also
- [[NASM Command Line]]
- [[Multi-line Macros]]
- [[Debug Info and .nolist Macros]]
- [[Effective Addresses]]
- [[Output Format ELF64]]
