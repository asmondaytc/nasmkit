---
tags: [nasm, reference, preprocessor]
---
# Context Stack

The context stack lets several macros share labels and values: one macro opens a context with `%push`, later macros refer to labels like `%$else` in that context, and a final macro closes it with `%pop`. It is how you write structured control flow (`IF`/`ELSE`/`ENDIF`, `REPEAT`/`UNTIL`) as macros, and how NASM implements `struc`/`istruc`. Contexts nest, so the structures can be nested too.

## Directives

| Directive | Effect |
|---|---|
| `%push [name]` | push a new context, optionally named |
| `%pop [name]` | remove the top context (with a name, NASM checks it matches) |
| `%repl name` | rename the top context, keeping its labels and macros |
| `%$name` | a label or single-line macro local to the **top** context |
| `%$$name` | the same name in the context **one below** the top (`%$$$name` two below…) |
| `%ifctx name` / `%ifnctx name` / `%elifctx name` | test the top context's name |
| `%isctx(name)` | function form, 1 or 0 |

`%$name` labels become `..@N.name` symbols, unique to each context instance, so two `IF` blocks never clash. Because they are `..@` labels they do not break ordinary local labels ([[Labels and Symbols#Local labels]]).

## Errors

```text
c1.asm:1: error: `%pop': context stack is empty
c2.asm:1: error: `%$x': context stack is empty
c5.asm:1: error: `%repl': context stack is empty
c7.asm:2: error: `%pop' in wrong context: a, expected b
```

A context left open at the end of the file (a missing `ENDIF`) is **not** reported by NASM 3.01. Have your closing macros check with `%ifctx` and use `%error`, as the example below does.

## Context-local macros

Single-line macros can be context-local too, and an inner context can read the outer one's:

```nasm
%push outer
%define %$v 1
%push inner
%define %$v 2
db %$v, %$$v        ; nasm -E:  db 2, 1
%pop
%pop
```

## A complete example: IF / ELSE / ENDIF and REPEAT / UNTIL

```nasm
; ctx.asm - structured IF / ELSE / ENDIF and REPEAT / UNTIL with the context stack
%include "io.inc"

%macro IF 1                  ; IF cc   (after a cmp/test)
  %push if
  j%-1 %$else                ; jump when the condition is false
%endmacro
%macro ELSE 0
  %ifctx if
    %repl else               ; same context, new name
    jmp %$endif
  %$else:
  %else
    %error "ELSE without IF"
  %endif
%endmacro
%macro ENDIF 0
  %ifctx if
  %$else:                    ; no ELSE: the false branch lands here
  %pop
  %elifctx else
  %$endif:
  %pop
  %else
    %error "ENDIF without IF"
  %endif
%endmacro

%macro REPEAT 0
  %push repeat
  %$top:
%endmacro
%macro UNTIL 1               ; UNTIL cc - loop back while cc is false
  %ifnctx repeat
    %error "UNTIL without REPEAT"
  %endif
  j%-1 %$top
  %pop
%endmacro

section .text
global _start
_start:
        mov     rbx, 1
        REPEAT
          mov   rax, rbx
          and   eax, 1
          test  eax, eax
          IF z                       ; nested inside REPEAT: its own context
            print_lit "even "
          ELSE
            print_lit "odd  "
          ENDIF
          print_udec rbx
          print_nl
          inc   rbx
          cmp   rbx, 4
        UNTIL a
        sys_exit 0
```
```text
odd  1
even 2
odd  3
even 4
```

How it works:

- `IF z` pushes a context named `if` and emits `jnz %$else` (`%-1` is the inverted condition; see [[Multi-line Macros#Condition-code parameters]]).
- `ELSE` renames the context to `else` with `%repl`, jumps over the else-branch to `%$endif`, and defines `%$else` where the false branch starts.
- `ENDIF` defines whichever label is still pending and pops.
- `REPEAT` / `UNTIL` work the same way. The `IF` inside the loop pushes its own context on top, so its `%$else` cannot collide with the loop's `%$top`.

`nasm -E` shows the generated labels:

```nasm
 ..@6.top:
 jnz ..@8.else
 ...
 jmp ..@8.endif
 ..@8.else:
 ...
 ..@8.endif:
```

[[Jcc]] and [[TEST]] are the instructions behind it; [[Condition Codes]] lists the `cc` names you can pass.

## How NASM's struc uses it

The standard `struc` macro pushes an unnamed context to remember the structure name between `struc` and `endstruc`, and `istruc` does the same for the instance's start address:

```nasm
%imacro struc 1-2.nolist 0
%push
%define %$strucname %1
[absolute %2]
%$strucname:
%endmacro
```

See [[Structures and Alignment#Under the hood]].

## How nasmkit's .if and loops use it

nasmkit's [[proc.inc]] is a full-size, real-world use of the context stack:

- [[if|.if]] does `%push nkif` and keeps a counter `%$n`; each [[elseif|.elseif]] and [[else|.else]] defines the label `%$next%[%$n]` for the previous branch and increments the counter; [[endif|.endif]] defines the last `%$next…` and `%$end`, then `%pop`. Because every block has its own context, `.if` blocks nest to any depth with no label clashes, and the labels come out as `..@12.end`, which never disturbs `.local` labels.
- `.endif` checks `%ifnctx nkif` first, so a stray or mismatched `.endif` stops with `fatal: .endif without a matching .if` instead of a confusing assembler error.
- [[while|.while]] and [[repeat|.repeat]] also push a context (`nkwhile`, `nkrepeat`) for the same pairing checks. But [[break|.break]] must find the innermost **loop** even from inside several `.if` contexts, and `%$` only reaches the innermost context. So loops additionally get file-wide numbers kept on a stack of single-line macros (`__nk_lstack1`, `__nk_lstack2`, …) and labels like `..@nkloop3_end`.
- [[proc]] does not use the context stack at all, for the same reason: [[return]] inside nested `.if` blocks must reach the proc's exit label.

Read `include/proc.inc` for the details.

## Stack frames with %arg and %local

`%arg` and `%local` give names to `rbp`-relative stack slots. They need a context and `%stacksize` to know the frame layout. In 64-bit code use `%stacksize flat64`:

```nasm
f:
%push mycontext
%stacksize flat64
%arg a:qword, b:qword            ; stack arguments at [rbp+16], [rbp+24]
%assign %$localsize 0
%local tmp:qword, cnt:dword      ; [rbp-8], [rbp-16]
  enter %$localsize, 0           ; %$localsize = 16
  mov rax, [a]                   ; 48 8B 45 10   mov rax, [rbp+16]
  mov [tmp], rax                 ; 48 89 45 F8   mov [rbp-8], rax
  mov dword [cnt], 1             ; C7 45 F0 01 00 00 00
  leave
  ret
%pop
```

`%arg` assumes arguments on the stack. In the System V ABI the first six integer arguments arrive in **registers** (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`), so `%arg` only fits the 7th argument onwards. `%local` is still handy for named locals. See [[Registers and Calling Conventions]], [[ENTER]], [[LEAVE]] and [[Stack Alignment]].

## See also
- [[proc.inc]]: nasmkit's `.if`/`.while`/`proc`, built on this
- [[Multi-line Macros]]
- [[Conditional Assembly]]
- [[Structures and Alignment]]
- [[Labels and Symbols]]
