---
tags: [instruction, group/data-movement]
---
# LEA

Load Effective Address: compute the address described by a memory operand and put the address itself (not the memory contents) in a register. Because the address formula is `base + index*scale + displacement`, `lea` is also a fast way to do small arithmetic without touching the flags.

**Forms:** `lea r16/r32/r64, m` · **Extension:** base

## Operation
```text
addr := base + index*scale + disp     ; scale is 1, 2, 4 or 8; disp is a signed 32-bit constant
                                      ; with default rel and a label: RIP + offset
DEST := addr truncated to the size of DEST
```
No memory is read. Nothing can fault (no page faults, no alignment checks).

## Flags
Not affected.

## Examples
```nasm
    mov rbx, 10
    mov rcx, 3
    lea rax, [rbx + rcx*4 + 7]    ; rax = 10 + 12 + 7 = 29
    lea rdx, [rbx + rbx*2]        ; rdx = 3 * rbx = 30

    mov rcx, 7
    lea rax, [rcx + rcx*4]        ; rax = 5*7 = 35
    add rax, rax                  ; rax = 70  (multiply by 10 without imul)

    lea rsi, [msg]                ; address of msg (RIP-relative under default rel)
    lea rdi, [rsi + rdx - 1]      ; pointer to the last byte of a buffer of length rdx
```
`lea` keeps the flags: after `mov eax, -1` / `add eax, 1` (CF and ZF set), `lea rax, [rax+5]` gives rax = 5 and CF, ZF are still set. Checked in gdb.

## Notes
- **Address vs contents:** `mov rax, [rbx+8]` reads memory at `rbx+8`; `lea rax, [rbx+8]` gives the number `rbx+8`. In C: `p = &a[i];` is `lea`, `x = a[i];` is `mov`.
- **Arithmetic idioms:** multiply by 2, 3, 4, 5, 8, 9 (`[r + r*k]` with k = 1, 2, 4, 8), add two registers and a constant into a third register, all without changing the flags. Compilers use this heavily. Three-component `lea` (base + index + displacement) can be slower (about 1 cycle more latency on many Intel cores); see [[Instruction Performance Basics]].
- **32-bit `lea`:** `lea eax, [rcx + rdx]` computes the full sum and keeps the low 32 bits (upper half cleared). With rax = 0xffffffff and rcx = 2, `lea eax, [rax + rcx]` gives 1 (wraps). `lib/term.asm` uses `lea edi, [rbx + 128]` to compute an exit status.
- **Taking the address of a label:** in nasmkit programs `lea rsi, [label]` is RIP-relative (`default rel`). `mov rsi, label` also works because nasmkit links non-PIE. The library uses `lea` throughout (`lea rsi, [errno_open]` in `lib/io.asm`).
- `lea rax, 5` (no brackets) is accepted by NASM with a warning and treated as the absolute address 5. Always use brackets.
- `rsp` cannot be an index register; `[rsp + rax*2]` is fine, `[rax + rsp*2]` is not. See [[Effective Addresses]] and [[Addressing Modes]].

## See also
- [[MOV]], [[IMUL]] (multiply by any constant), [[ADD]], [[SHL]]
- [[Effective Addresses]], [[Addressing Modes]]
