---
tags: [instruction, group/data-movement, group/atomic]
---
# XCHG

Swap the contents of two operands. With a memory operand the swap is **atomic**: the CPU locks the memory location automatically, as if a [[LOCK]] prefix were present.

**Forms:** `xchg r/m, r` · `xchg r, r/m` · `xchg rax/eax/ax, r` (short form) · operand sizes 8/16/32/64 · **Extension:** base

## Operation
```text
TEMP := DEST
DEST := SRC
SRC  := TEMP
(32-bit forms clear bits 63..32 of both registers; 8/16-bit forms keep the other bits)
if one operand is memory: the read and write happen as one locked, atomic operation
```

## Flags
Not affected.

## Examples
```nasm
    mov eax, 1
    mov edx, 2
    xchg eax, edx             ; rax = 2, rdx = 1

    mov rax, -1
    mov rdx, 0x1234
    xchg ax, dx               ; rax = 0xffffffffffff1234, rdx = 0xffff (16-bit: rest kept)

    mov rax, 5
    xchg rax, [buf]           ; atomic: rax = old [buf], [buf] = 5
```

## Notes
- **`xchg` with memory is always locked**, so it is a full memory barrier and much slower than a register `mov` (typically around 20 cycles on current cores, varies by CPU). It is the classic way to build a spinlock: `mov eax, 1` / `xchg eax, [lock]` / `test eax, eax` / `jnz retry`. See [[CMPXCHG]], [[XADD]], [[PAUSE]].
- To swap two registers in non-atomic code, three `mov`s through a spare register are often as fast; `xchg reg, reg` is 2-3 micro-ops on many CPUs. Avoid it in hot loops.
- **`xchg eax, eax` is not a no-op in 64-bit mode**: it clears the upper half of `rax`. NASM encodes it as `87 c0` (verified: rax = -1 becomes 0xffffffff). The one-byte `90` is [[NOP]], which NASM emits for `nop` and for `xchg rax, rax` (as `48 90`).
- In C there is no single operator; `atomic_exchange()` from `<stdatomic.h>` compiles to `xchg`.

## See also
- [[MOV]], [[BSWAP]], [[XADD]], [[CMPXCHG]], [[LOCK]]
