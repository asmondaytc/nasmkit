---
tags: [instruction, group/string]
aliases: [LODSB, LODSW, LODSD, LODSQ]
---
# LODS

Load one element from `[rsi]` into `al`/`ax`/`eax`/`rax`, then step `rsi` by the element size. Used as "get next character" in parsing loops.

**Forms:** `lodsb` (`AC`) · `lodsw` (`66 AD`) · `lodsd` (`AD`) · `lodsq` (`48 AD`) · **Extension:** base

## Operation
```text
al / ax / eax / rax = mem[rsi]
rsi += size   (DF = 0)   or   rsi -= size   (DF = 1)
```
`lodsd` writes `eax` and therefore zeroes the upper half of `rax`; `lodsb` and `lodsw` leave the rest of `rax` unchanged (see [[Operand Sizes and Zero Extension]]).

## Flags
Not affected.

## Examples
Sum the digits of a NUL-terminated string:
```nasm
    lea rsi, [text]
    xor ebx, ebx            ; sum
    xor eax, eax            ; upper bits of rax stay 0
.next:
    lodsb                   ; al = *rsi++
    test al, al
    jz  .done
    sub al, '0'
    add rbx, rax
    jmp .next
.done:
```

Walking backwards (see [[CLD]]): with `std`, `lea rsi, [src+4]` / `lodsb` / `lodsb` returns `src[4]` then `src[3]`. Checked on this machine with "hello world": `'o'`, then `'l'`.

## Notes
- `rep lodsb` assembles and runs, but it only leaves the *last* element in `al`. It is not useful.
- `lodsb` merges into `al` (the rest of `rax` is kept), which creates a dependency on the old `rax`. `movzx eax, byte [rsi]` / `inc rsi` avoids that and is never slower. Use whichever reads better.

## See also
- [[STOS]], [[MOVS]], [[SCAS]], [[CMPS]], [[REP]], [[CLD]]
- [[parse_udec]]: a library digit parser
