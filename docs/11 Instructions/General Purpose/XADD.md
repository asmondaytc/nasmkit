---
tags: [instruction, group/atomic]
---
# XADD

Exchange and add: the destination receives `dest + src`, and the source register receives the **old** destination value. With [[LOCK]] on a memory destination it is an atomic fetch-and-add.

**Forms:** `xadd r/m8, r8` · `xadd r/m16, r16` · `xadd r/m32, r32` · `xadd r/m64, r64` · **Extension:** base (486+)

## Operation
```text
temp = dest + src
src  = dest          ; old value
dest = temp
```

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| as `add` | ✓ | ✓ | ✓ | ✓ | ✓ |

Flags describe the sum that was stored.

## Examples
```nasm
section .data
cnt: dq 10

section .text
    mov ebx, 5
    lock xadd [cnt], rbx    ; rbx = 10 (old), [cnt] = 15
```
Checked on this machine: `rbx` = `0xa`, `[cnt]` = `0xf`.

Hand out unique ticket numbers to several workers (each gets a different `rax`):
```nasm
    mov eax, 1
    lock xadd [next_ticket], rax   ; rax = my ticket, counter advanced
```

Atomic subtract and test for zero (reference counting):
```nasm
    mov rax, -1
    lock xadd [refcount], rax      ; rax = old count
    cmp rax, 1
    je  .last_reference            ; old was 1 -> now 0: free the object
```
(`lock dec qword [refcount]` / `jz` does the same when you do not need the old value.)

## Notes
- Without `lock`, `xadd` on memory is not atomic. Unlike [[XCHG]], it is not implicitly locked.
- `xadd reg, reg` works and is occasionally handy (swap and sum), but it is uncommon.
- The `lock xadd` form is how C11 `atomic_fetch_add` compiles on x86.

## See also
- [[LOCK]]: what may be locked and what it costs
- [[CMPXCHG]]: general compare-and-swap
- [[XCHG]], [[ADD]]
