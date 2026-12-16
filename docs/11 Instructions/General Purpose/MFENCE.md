---
tags: [instruction, group/atomic]
aliases: [LFENCE, SFENCE]
---
# MFENCE

Memory fences. `mfence` makes every load and store before it globally visible before any load or store after it. `sfence` orders stores only; `lfence` waits until all earlier instructions have completed locally and is mainly used as an execution barrier.

**Forms:** `mfence` (`0F AE F0`) · `lfence` (`0F AE E8`) · `sfence` (`0F AE F8`) · **Extension:** SSE2 (`mfence`, `lfence`), SSE (`sfence`); present on every x86-64 CPU

## Operation
| Instruction | Orders | Typical use |
|---|---|---|
| `mfence` | all earlier loads **and** stores before all later loads and stores | the one reordering x86 allows: a store followed by a load of a *different* address |
| `sfence` | earlier stores before later stores | after non-temporal stores (`movnti`, `movntdq`) or `clflushopt`, which are weakly ordered |
| `lfence` | no later instruction *starts* until all earlier ones have completed locally (Intel; on AMD it is "dispatch-serialising" when the OS enables it or the CPU reports it as always serialising, and Linux makes sure of it) | timing with [[RDTSC]]; a speculation barrier (Spectre v1) |

## The x86 memory model in one paragraph
x86-64 is "total store order" (TSO). For ordinary memory a core never reorders loads with other loads, stores with other stores, or a load followed by a later store. The **only** visible reordering is that a store can become visible to other cores *after* a later load from a different address (the store sits in the store buffer). So:
- A spinlock release is a plain `mov` (see [[PAUSE]]); acquire/release semantics are free.
- You need a full fence only for store→load patterns such as Dekker/Peterson locks or sequentially consistent stores (C11 `memory_order_seq_cst` store compiles to `xchg` or `mov` + `mfence`).
- Every [[LOCK]]-prefixed instruction and [[XCHG]] with memory is already a full fence.

## Flags
Not affected.

## Examples
Sequentially consistent store (what a C compiler generates for `atomic_store(&flag, 1)`):
```nasm
    mov dword [flag], 1
    mfence                  ; or: mov eax, 1 / xchg eax, [flag]
```

Non-temporal (cache-bypassing) stores, then publish a "done" flag:
```nasm
    movnti [rdi], rax       ; weakly ordered
    movnti [rdi+8], rdx
    sfence                  ; make them visible before ...
    mov byte [done], 1      ; ... the ordinary store that announces them
```

Measure a code region with the time-stamp counter:
```nasm
    lfence                  ; earlier work finishes before the read
    rdtsc
    lfence                  ; later work does not start before the read
```
A complete timing program is in [[RDTSC]].

## Notes
- `mfence` costs tens of cycles (more than a locked instruction on some cores); `lock add qword [rsp], 0` is a common cheaper full barrier.
- Fences do **not** make anything atomic; they only order. Use [[LOCK]] for read-modify-write.
- `lfence` does not wait for stores to drain; it is not a full serialising instruction. For timing that is what you want. `cpuid` serialises fully everywhere but is slow and clobbers four registers.
- For device memory and write-combining memory (not reachable from ordinary user programs) the rules are weaker; that is where fences matter most in drivers.

## See also
- [[LOCK]], [[XCHG]], [[CMPXCHG]]
- [[PAUSE]]: spin-wait
- [[RDTSC]]: timing
- [[SSE Data Movement]]: non-temporal stores
- [[Instruction Performance Basics]]
