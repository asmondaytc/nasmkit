---
tags: [recipe, proc]
---
# Recipe - Structured Programs with proc

**Goal:** write programs as functions with named arguments, and loops and decisions without a maze of labels, while still seeing every instruction. The tool is [[proc.inc]].

## The same program, two ways

FizzBuzz for 1 to 15: print `Fizz` for multiples of 3, `Buzz` for multiples of 5, `FizzBuzz` for both, the number otherwise.

### Plain: labels and jumps

```nasm
; fizz_plain.asm - FizzBuzz 1..15 with plain labels and jumps
%include "io.inc"

section .text
global _start
_start:
    mov rbx, 1                  ; n
.next:
    cmp rbx, 15
    jg .done
    mov rax, rbx
    xor edx, edx
    mov ecx, 15
    div rcx
    test rdx, rdx
    jnz .not15
    print_lit "FizzBuzz"
    jmp .printed
.not15:
    mov rax, rbx
    xor edx, edx
    mov ecx, 3
    div rcx
    test rdx, rdx
    jnz .not3
    print_lit "Fizz"
    jmp .printed
.not3:
    mov rax, rbx
    xor edx, edx
    mov ecx, 5
    div rcx
    test rdx, rdx
    jnz .not5
    print_lit "Buzz"
    jmp .printed
.not5:
    print_udec rbx
.printed:
    print_lit " "
    inc rbx
    jmp .next
.done:
    print_nl
    sys_exit 0
```

### Structured: proc, .if, .while

```nasm
; fizz_proc.asm - FizzBuzz 1..15 with proc, .if and .while
%include "proc.inc"
%include "io.inc"

section .text
global _start

; divides(n, d) -> rax = 1 if d divides n, else 0
proc divides, n, d
    mov rax, [n]
    xor edx, edx
    div qword [d]
    .if rdx == 0
        return 1
    .endif
    return 0
endproc

proc fizzbuzz, n
    invoke divides, [n], 15
    .if rax
        print_lit "FizzBuzz"
        return
    .endif
    invoke divides, [n], 3
    .if rax
        print_lit "Fizz"
        return
    .endif
    invoke divides, [n], 5
    .if rax
        print_lit "Buzz"
        return
    .endif
    print_udec qword [n]
endproc

_start:
    mov rbx, 1
    .while rbx <= 15
        invoke fizzbuzz, rbx
        print_lit " "
        inc rbx
    .endw
    print_nl
    sys_exit 0
```

Both print:

```text
1 2 Fizz 4 Buzz Fizz 7 8 Fizz Buzz 11 Fizz 13 14 FizzBuzz 
```

## What changed

| Plain | Structured |
|---|---|
| 7 labels (`_start` plus 6 local ones: `.next`, `.not15`, `.printed`…) whose names carry the logic | none of your own: [[if|.if]] / [[while|.while]] make them |
| the division test written out three times | one proc, `divides`, called with [[invoke]] |
| `n` lives in `rbx` for the whole program | `n` is a named argument, `[n]`, inside `fizzbuzz` |
| `jg .done`: you pick the right jump for "greater, signed" | `.while rbx <= 15`: the macro picks `jg` for the exit |
| 849 bytes of code (`.text`, with the library's print routines) | 961 bytes: the extra prologues, epilogues and calls |

The structured version costs a few calls and frames. In return each piece can be read, tested and reused on its own, and the jumps are generated correctly every time.

## Step by step

1. **`%include "proc.inc"`** gives [[proc]], [[endproc]], [[local]], [[uses]], [[return]], [[invoke]] and the control-flow macros. It also includes [[ccall.inc]] (and through it [[syscalls.inc]]).
2. **`proc divides, n, d`** starts a function whose first two arguments, from `rdi` and `rsi`, are stored in the frame as `[n]` and `[d]`. The body uses them like variables: `div qword [d]`.
3. **`.if rdx == 0` / `return 1` / `.endif`**: one `cmp` and one `jne`. [[return]] sets `rax` and jumps to the exit.
4. **`proc fizzbuzz, n`** calls `divides` three times. [[invoke]] puts the arguments in `rdi`, `rsi` and calls it; the answer is in `rax`, which `.if rax` tests directly. Nothing prints between the call and the test, so `rax` is still the answer (see the warning in [[if|.if]]).
5. **`.while rbx <= 15`** in `_start`: the loop counter is in `rbx` because every `invoke` and every print macro may change `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11`. `rbx` survives calls (procs that change it must say [[uses]] `rbx`).

## Variations

- **Locals instead of registers:** inside a proc, `local i` and `.while qword [i] <= 15` keep the counter in memory, safe from any call. A local can be a buffer or a struct: `local st:Stat_size` (a `struct stat`, [[syscalls.inc]]), `local items:Item_size * 4` ([[local]]).
- **Early exit from a loop:** [[break|.break]] `rax == 0`; skip one pass: [[continue|.continue]] `rbx == 13`.
- **At least once:** [[repeat|.repeat]] / [[until|.until]] tests at the bottom.
- **Callbacks:** a proc is a C function: [[vec_sort]] calls one to compare two items ([[Recipe - Count Words with a Map]]), and `tests/proc_c_test.asm` hands one to libc's `qsort`.

## Pitfalls

- Spaces around operators: `.if rax == 0`, not `rax==0`.
- Signed or unsigned: `<` is signed, `u<` unsigned. A size or address compared with `<` breaks above 2⁶³.
- Memory on the left needs a size: `.if qword [count] > 0`.
- `.if rax` right after a print macro tests the print's byte count. [[nklint]] (run by nkbuild) warns about a register read after a macro or call changed it.

## See also
- [[proc.inc]], [[proc]], [[if|.if]], [[while|.while]]
- [[Registers and Calling Conventions]], [[Clobbered Registers]]
- [[Example - wc]]: a larger program in the plain style
