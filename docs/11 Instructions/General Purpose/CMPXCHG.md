---
tags: [instruction, group/atomic]
---
# CMPXCHG

Compare and exchange: compare the accumulator (`al`/`ax`/`eax`/`rax`) with the destination. If equal, store the source in the destination (ZF = 1). If not, load the destination into the accumulator (ZF = 0). With [[LOCK]] it is the atomic compare-and-swap (CAS) on which lock-free algorithms are built.

**Forms:** `cmpxchg r/m8, r8` · `cmpxchg r/m16, r16` · `cmpxchg r/m32, r32` · `cmpxchg r/m64, r64` · **Extension:** base (486+)

## Operation
```text
compare accumulator with dest      ; flags as for CMP accumulator, dest
if accumulator == dest:
    ZF = 1;  dest = src
else:
    ZF = 0;  accumulator = dest
```
The processor always writes the destination (with its own old value on failure), so a locked `cmpxchg` is a full write access either way.

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| as `cmp rax, dest` | ✓ | ✓ | 1 = swapped | ✓ | ✓ |

## Examples
```nasm
section .data
cnt: dq 15

section .text
    mov rax, 15             ; expected value
    mov rcx, 100            ; new value
    lock cmpxchg [cnt], rcx ; [cnt] == 15 -> [cnt] = 100, ZF = 1

    mov rax, 15             ; expected (now wrong)
    mov rcx, 7
    lock cmpxchg [cnt], rcx ; [cnt] = 100 != 15 -> rax = 100, ZF = 0, [cnt] unchanged
```
Checked on this machine: first ZF = 1 and `[cnt]` = 100; second ZF = 0 and `rax` = 100.

### The CAS loop
Any read-modify-write can be made atomic with a retry loop. Atomic maximum: store `rdi` in `[max]` if it is larger.

```nasm
    mov rax, [max]          ; current value
.retry:
    cmp rdi, rax
    jle .done               ; not larger: nothing to do
    lock cmpxchg [max], rdi ; still rax? then store rdi
    jnz .retry              ; someone changed it: rax now holds the new value, try again
.done:
```
No reload is needed in the loop: a failed `cmpxchg` already put the current value in `rax`.

## Notes
- The **accumulator is implicit**. It is easy to forget that `rax` is both an input and, on failure, an output.
- **ABA problem.** CAS only checks the value. If it changed from A to B and back to A between your load and your CAS, the CAS succeeds. Pointer-based lock-free structures pair the pointer with a counter and use [[CMPXCHG16B]].
- Without `lock`, `cmpxchg` is not atomic with respect to other cores.
- C11 `atomic_compare_exchange_strong` compiles to `lock cmpxchg`.

## See also
- [[CMPXCHG16B]] (CMPXCHG8B): double-width CAS
- [[LOCK]], [[XADD]], [[XCHG]]
- [[PAUSE]]: back off in a retry loop under contention
- [[CMOVcc]]: the non-atomic conditional move
