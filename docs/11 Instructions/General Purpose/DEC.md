---
tags: [instruction, group/arithmetic]
---
# DEC

Subtract 1 from the operand. Unlike `sub x, 1`, it **does not change the carry flag**.

**Forms:** `dec r/m8` · `dec r/m16` · `dec r/m32` · `dec r/m64` · **Extension:** base

## Operation
```text
DEST := DEST - 1
CF unchanged
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| **not affected** | set if 0x8000… → 0x7fff… | top bit | result = 0 | borrow from bit 4 | parity of low byte |

## Examples
```nasm
    stc
    mov eax, 1
    dec eax                   ; eax = 0, ZF=1, CF still 1

    ; count down loop: runs the body 10 times
    mov ecx, 10
.loop:
    ; ... body ...
    dec ecx
    jnz .loop                 ; ZF=1 when ecx reaches 0
```

## Notes
- `dec` + `jnz` is the usual count-down loop; it is faster on modern CPUs than the [[LOOP]] instruction, and on Intel (Sandy Bridge and later) `dec`/`jnz` macro-fuse into one micro-op.
- To detect going below zero, use `sub ecx, 1` / `jc` (CF is the borrow) or `dec ecx` / `js` (if the value is signed).
- Memory operands need a size: `dec qword [n]`.
- In C: `--i` or `i--`.

## See also
- [[INC]], [[SUB]], [[LOOP]], [[Jcc]], [[Flags Register]]
