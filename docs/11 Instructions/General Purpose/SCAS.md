---
tags: [instruction, group/string]
aliases: [SCASB, SCASW, SCASD, SCASQ]
---
# SCAS

Compare `al`/`ax`/`eax`/`rax` with the element at `[rdi]` (flags as for `cmp al, [rdi]`), then step `rdi`. With `repne` it searches for a value: the x86 `memchr`, and the classic `strlen`.

**Forms:** `scasb` (`AE`) · `scasw` (`66 AF`) · `scasd` (`AF`) · `scasq` (`48 AF`) · **Extension:** base

## Operation
```text
temp = al/ax/eax/rax - mem[rdi]    ; flags set like CMP
rdi += size                        ; or -= with DF = 1
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| as `cmp al, [rdi]` | ✓ | ✓ | ✓ | ✓ | ✓ |

## Examples
`strlen` with `repne scasb`:
```nasm
    lea rdi, [src]          ; "hello world", 0
    xor eax, eax            ; al = 0: the byte to find
    mov rcx, -1             ; no limit
    repne scasb             ; stops AFTER the 0 byte
    not rcx                 ; rcx = length + 1
    dec rcx                 ; rcx = 11
```
How the arithmetic works: `rcx` started at −1 and was decremented once per byte examined, *including* the terminator, so it ends at −1 − (len + 1). `not x` = −1 − x, so `not rcx` = len + 1. Checked on this machine: 11.

Find a character, with a limit:
```nasm
    mov rdi, buf
    mov rcx, buf_len
    mov al, 10              ; newline
    repne scasb
    jne .not_found          ; ZF = 0: ran out of bytes
    lea rax, [rdi-1]        ; rax = address of the newline
```

## Notes
- **Termination**: `repne scas` stops when `rcx` = 0 or a match is found (ZF = 1). Test ZF afterwards; see [[REP#Termination]].
- After a match `rdi` points **one past** the match.
- **Speed**: `repne scasb` is not fast-string optimised; it works more or less byte by byte, several cycles per byte on many cores. Fast string-length code uses SSE2 instead: [[PCMPEQB]]/[[PMOVMSKB]] check 16 bytes per step. The library [[strlen]] macro does that (aligned 16-byte blocks), and libc's `strlen` uses SSE2/AVX2.
- `scas` compares against the accumulator; to compare two memory buffers use [[CMPS]].

## See also
- [[REP]], [[CMPS]], [[LODS]], [[CLD]]
- [[strlen]], [[Strings - Length vs NUL-terminated]]
