---
tags: [macro, layer/proc, control-flow]
layer: "[[proc.inc]]"
aliases: [".repeat"]
macro: ".repeat"
---
# .repeat

Start a loop whose condition is tested at the **bottom**, by [[until|.until]]. The body always runs at least once (a `do { } while` in C, but with the opposite sense: it stops when the condition becomes true).

## Syntax
```nasm
.repeat
    ...
.until CONDITION
```

## Result
The body runs, then `CONDITION` is tested; the loop repeats until it is true.

## Registers
- **Clobbers:** nothing (`.repeat` is only a label; [[until|.until]] sets the flags)
- **Preserves:** every register

## Example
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

The digit count is a natural `.repeat`: even `0` has one digit, so the body must run once before the test.

## Notes
- [[break|.break]] and [[continue|.continue]] work inside `.repeat` too. `.continue` jumps to the `.until` test, not to the top.
- `.repeat` without `.until` inside a proc: `fatal: unclosed .repeat before endproc`.

## Under the hood
```nasm
    ; .repeat / body / .until rax == 0  becomes:
    ; top:
    ;     (body)
    ; cont:
    ;     cmp rax, 0
    ;     jne top
    ; end:
```

## See also
- [[until|.until]], [[while|.while]]
- [[if|.if]]: conditions in detail
- [[proc.inc]]
