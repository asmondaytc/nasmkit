---
tags: [instruction, group/string]
aliases: [STOSB, STOSW, STOSD, STOSQ]
---
# STOS

Store `al`/`ax`/`eax`/`rax` at `[rdi]`, then step `rdi` by the element size. With [[REP]] it fills `rcx` elements: the x86 `memset`.

**Forms:** `stosb` (`AA`) · `stosw` (`66 AB`) · `stosd` (`AB`) · `stosq` (`48 AB`) · **Extension:** base

## Operation
```text
mem[rdi] = al / ax / eax / rax     ; 1, 2, 4 or 8 bytes
rdi += size   (DF = 0)   or   rdi -= size   (DF = 1)
```

## Flags
Not affected.

## Examples
```nasm
    lea rdi, [buf]
    mov rax, 0x4141414141414141
    mov ecx, 4
    rep stosq               ; buf = 32 bytes of 'A'
```
Checked on this machine: `qword [buf+24]` = `0x4141414141414141` afterwards.

Zero a buffer of `rdx` bytes:
```nasm
    mov rdi, buffer
    mov rcx, rdx
    xor eax, eax
    rep stosb
```

Build output one character at a time (no `rep`):
```nasm
    mov al, '['
    stosb                   ; [rdi] = '[', rdi += 1
    ; ...
```

## Notes
- `rep stosb` benefits from ERMS like `rep movsb`; see [[REP#Fast strings]].
- `rdi` is left pointing just past the last element written, which is handy for appending.
- The destination is always `es:rdi`; no segment override is possible (and none is needed on Linux).

## See also
- [[REP]], [[MOVS]], [[LODS]], [[CLD]]
