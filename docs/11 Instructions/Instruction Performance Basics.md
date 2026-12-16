---
tags: [instruction, concept, performance]
---
# Instruction Performance Basics

What makes assembly code fast or slow on a modern out-of-order x86-64 core, and how to measure it without fooling yourself. Correctness first: most programs in this kit spend their time in system calls and libraries, and none of this matters for them. When it does matter, these are the ideas you need.

Numbers below are **typical and approximate**, mostly for recent Intel (Skylake and later) and AMD (Zen 2–4) desktop cores. The standard sources are Agner Fog's *instruction tables* and *microarchitecture guide*, uops.info, and the Intel and AMD optimisation manuals. When a number matters, measure on your machine.

## Latency and throughput
Every instruction has two costs:

- **Latency**: cycles from when its inputs are ready until its result can be used by the next instruction.
- **Throughput** (reciprocal): how often a new, *independent* instruction of that kind can start; 0.25 means four per cycle.

| Instruction | Latency (cycles) | Reciprocal throughput | Notes |
|---|---|---|---|
| `add`, `sub`, `and`, `or`, `xor`, `cmp`, `inc`, `mov r, r` | 1 | 0.25 | 4 ALUs on most current cores |
| `lea r, [b + i*s]` | 1 | 0.5 or better | 3-component `lea` is slower on some cores |
| `imul r64, r64` | 3 | 1 | |
| `mul r64` (128-bit result) | 3–4 | 1–2 | also writes `rdx` |
| `div r64` / `idiv r64` | ~10–90 | ~6–80 | varies with the core and the operand values; far faster on Zen 2+/Ice Lake+ than on Skylake; 32-bit division is cheaper |
| `popcnt`, `lzcnt`, `tzcnt` | 1–3 | 1 | |
| load from L1 cache | 4–5 | 0.5 | 2–3 loads per cycle |
| `addsd`, `mulsd` | 3–4 | 0.5 | |
| `divsd` | 13–20 | 4–5 | |
| `sqrtsd` | 15–20 | 4–9 | |
| a `lock`ed instruction | ~8–25 | | see [[LOCK]] |
| mispredicted branch | ~15–20 cycles lost | | |

## Dependency chains
Independent instructions run in parallel; dependent ones wait for each other. The time a loop takes is often set by its longest **dependency chain**, not by the number of instructions.

```nasm
; chain.asm - latency vs throughput: one dependency chain vs four
%include "io.inc"

N equ 10000000

; tsc_read REG: fenced read of the time-stamp counter into REG
%macro tsc_read 1               ; %1 = 64-bit register to receive the TSC
    lfence                      ; wait for earlier instructions to finish
    rdtsc                       ; edx:eax = time-stamp counter
    lfence                      ; keep later instructions from starting early
    shl rdx, 32
    or rax, rdx
    mov %1, rax
%endmacro

section .text
global _start
_start:
    ; --- one chain: every imul needs the previous result
    mov eax, 1
    mov ecx, N
    tsc_read r12
.dep:
    imul rax, rax               ; 4 imuls, each waits for the one before
    imul rax, rax
    imul rax, rax
    imul rax, rax
    dec ecx
    jnz .dep
    tsc_read r13
    sub r13, r12
    print_lit "dependent:   "
    print_udec r13
    print_lit " ticks", 10

    ; --- four chains: the imuls are independent of each other
    mov eax, 1
    mov ebx, 1
    mov esi, 1
    mov edi, 1
    mov ecx, N
    tsc_read r12
.indep:
    imul rax, rax
    imul rbx, rbx
    imul rsi, rsi
    imul rdi, rdi
    dec ecx
    jnz .indep
    tsc_read r13
    sub r13, r12
    print_lit "independent: "
    print_udec r13
    print_lit " ticks", 10
    sys_exit 0
```
```text
dependent:   101356320 ticks
independent: 33460210 ticks
```
Both loops execute exactly the same number of `imul`s (40 million). The dependent version is limited by `imul` *latency* (3 cycles each); the independent one by `imul` *throughput* (one per cycle). The ratio, about 3×, is the latency/throughput ratio. (The TSC runs at a fixed rate, not the core clock; see [[RDTSC]].)

**Practical consequence:** to sum an array fast, keep several accumulators (`rax`, `rbx`, …) and add them at the end; to compute a polynomial, consider splitting the chain.

## Breaking dependencies: `xor eax, eax`
Writing a register normally depends on nothing, but some instructions *read* their destination: partial writes (`mov al, …`), `setcc`, `popcnt`/`lzcnt`/`tzcnt` on some Intel cores (a false dependency on the destination), `cvtsi2sd` (merges into the `xmm` register).

Zeroing idioms break these chains:
- `xor eax, eax` (and `sub eax, eax`, `pxor xmm0, xmm0`, `vxorps`) is recognised by the CPU as "result = 0, depends on nothing". It is handled at register-rename time, often using no execution unit at all.
- It is 2 bytes, against 5 for `mov eax, 0`. Writing `eax` also clears all of `rax` ([[Operand Sizes and Zero Extension]]), so `xor rax, rax` only wastes a REX byte.
- It **changes the flags** (ZF = 1, CF = OF = 0). Where flags must survive, use `mov eax, 0`.

```nasm
    xor eax, eax            ; before the compare, not after (it clobbers flags)
    cmp rdi, rsi
    setl al                 ; rax = 0 or 1, no merge with an old value
```

## Partial registers and flags
- Writing `al`/`ah`/`ax` and then reading `eax`/`rax` may cost a merge µop or a stall (old Intel cores stalled for several cycles). Prefer `movzx eax, byte [m]` to `mov al, [m]`.
- `inc`/`dec` leave CF unchanged, which once caused partial-flag stalls on Intel cores before Sandy Bridge; on current cores they are fine. Some compilers still prefer `add reg, 1`.

## Branches and prediction
Modern CPUs guess the outcome of every branch and keep executing. A correct guess costs almost nothing; a wrong one throws away the speculative work: roughly **15–20 cycles** on current cores.

- Predictable branches (loop back-edges, error checks that never fire) are almost free.
- Data-dependent branches on random data (sorting, comparing random values) mispredict often. Replace them with [[CMOVcc]], [[SETcc]], masks (`sbb eax, eax`), or SIMD compares when the work on both paths is small.
- **Macro-fusion**: a `cmp` or `test` immediately followed by a `jcc` is decoded as one operation on current Intel and AMD cores (Intel also fuses `add`/`sub`/`and`/`inc`/`dec` with `jcc`). Keep the pair adjacent; do not put a `mov` between them.
- Indirect jumps ([[JMP]] through a table) and `ret` are predicted too; keep `call`/`ret` balanced so the return-stack predictor stays correct ([[CALL]]).

## Memory and caches
| Level | Typical size per core | Latency (cycles) |
|---|---|---|
| L1 data | 32–48 KiB | 4–5 |
| L2 | 512 KiB – 2 MiB | 12–15 |
| L3 (shared) | several to tens of MiB | 40–50 |
| DRAM | – | 200–400+ (60–100 ns) |

- Memory moves in **64-byte cache lines**. Touching one byte loads the whole line; walking memory sequentially uses every byte fetched and lets the hardware prefetcher run ahead. Striding or chasing pointers does not.
- **Alignment.** Loads and stores that cross a 64-byte line cost extra; crossing a 4 KiB page costs more. Align arrays to their element size at least, and hot buffers to 64 bytes (`align 64` / `alignb 64`, see [[Structures and Alignment]]). SSE `movaps`/`movdqa` require 16-byte alignment and fault otherwise.
- Store-to-load forwarding: a load that reads what a recent store wrote is fast if it reads the same or a contained address range; a wider load over two smaller stores stalls.
- A program that misses the cache is usually limited by memory, not by instruction count. Fewer instructions will not help; better locality will.

## Code alignment and size
- Aligning hot loop starts to 16 or 32 bytes sometimes helps the decoders and the micro-op cache; often it makes no difference. NASM pads with efficient NOPs under `%use smartalign` ([[NOP]]).
- Shorter encodings matter mainly for big hot loops: prefer 32-bit operations (`mov eax, 1` over `mov rax, 1`, though NASM already shortens that one), and avoid needless REX prefixes.

## Slow instructions to know about
| Avoid in hot code | Because | Instead |
|---|---|---|
| `div`, `idiv` | tens of cycles | multiply by a reciprocal constant; shifts for powers of two |
| `enter` | microcoded | `push rbp` / `mov rbp, rsp` / `sub rsp, N` ([[ENTER]]) |
| `loop` on Intel | several µops | `dec ecx` / `jnz` ([[LOOP]]) |
| `xchg reg, [mem]` when you need no atomicity | implicitly locked | two `mov`s |
| `repne scasb`, `repe cmpsb` | no fast path | SSE2 compares ([[SCAS]]) |
| `bt`/`bts` with a **memory** operand and register bit index | can address far beyond the operand; microcoded | load, then `bt reg, reg` |
| `cpuid`, `popf`, `mfence` | serialising or slow | do them outside loops |
| x87 for new code | stack juggling, no vectors | SSE2 scalar ([[Doubles and SSE Registers]]) |

## Measuring
- Time with [[RDTSC]] fenced by `lfence`, or `rdtscp` at the end. Remember TSC ticks are not core cycles.
- Repeat the measured code many times; run the measurement several times; take the minimum or the median.
- Warm up caches and predictors with an untimed first pass.
- Measure realistic data. A loop whose data fit in L1 cache says little about the same loop on data that do not; a branch that is predictable in the benchmark may not be in real use.
- For cycle-accurate counts use `perf stat -e cycles,instructions ./build/prog` (reads the hardware counters) and compute instructions per cycle (IPC).
- uops.info and Agner Fog's tables give per-instruction latencies; `llvm-mca` can estimate a loop's throughput from its source.

## See also
- [[RDTSC]], [[MFENCE]]: timing
- [[Operand Sizes and Zero Extension]]: partial registers
- [[Jcc]], [[CMOVcc]], [[SETcc]]
- [[REP#Fast strings]]: block copies
- [[LOCK]]: cost of atomics
- [[x86-64 Instruction Set]]
