---
tags: [macro, layer/io]
layer: "[[io.inc]]"
---
# print_nl

Write a newline (byte 10, `\n`) to stdout.

## Syntax
```nasm
print_nl
```

## Parameters
None.

## Result
- One byte, 10, is written to stdout with a `write` system call.
- `rax` = 1, or `-errno` if the write failed.

## Registers
- **Clobbers:** rax, rcx, r11 (the `syscall` instruction), rdi, rsi, rdx
- **Preserves:** everything else: rbx, rbp, r8–r10, r12–r15, rsp

## Example
```nasm
%include "syscalls.inc"
%include "io.inc"

section .text
global _start
_start:
    mov rbx, 3                  ; rbx survives print_nl; rdx would not
.loop:
    print_udec rbx
    print_nl
    dec rbx
    jnz .loop
    sys_exit 0
```
```text
3
2
1
```

## Notes
- `print_nl` is a direct `write` system call (it is `print_lit 10`), not a call into `libnasmkit`. Its clobber list is the syscall list, which is different from the `nk_*` macros around it. Note that **`rdx` is clobbered**: a loop counter in `rdx` does not survive. See [[Clobbered Registers]].
- There is no `eprint_nl`. For stderr write `eprint_lit 10`.
- To end a line inside a literal, put the 10 in the literal: `print_lit "done", 10` is one system call instead of two.
- In [[term_raw]] mode output processing is unchanged, so `\n` still moves to the start of the next line on a terminal.

## Under the hood
```nasm
    ; print_nl  expands to print_lit 10:
    [section .rodata]
    ..@n.s: db 10             ; a private 1-byte string
    __SECT__
    push 1                    ; STDOUT
    push ..@n.s
    push 1                    ; length
    pop rdx
    pop rsi
    pop rdi
    mov eax, 1                ; SYS_write
    syscall
```

## See also
- [[print_lit]], [[eprint_lit]]: write a literal string
- [[sys_write]]
- [[print_udec]], [[print_cstr]]
