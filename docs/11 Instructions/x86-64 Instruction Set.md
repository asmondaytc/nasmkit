---
tags: [instruction, moc]
---
# x86-64 Instruction Set

The map of the instruction reference. Every instruction note in the vault is listed here, grouped, with one line each. Instructions without a note of their own are in the [[#Other instructions you may meet]] table at the end, so this page together with the family notes covers everything a user-mode Linux program can reasonably use.

The syntax throughout is NASM's Intel syntax (`mov dest, src`). If you read GCC or objdump output in AT&T syntax, see [[GAS vs NASM Syntax]].

## Start here
| Note | What it explains |
|---|---|
| [[Flags Register]] | CF, ZF, SF, OF, PF, AF, DF and friends: who sets them, who reads them |
| [[Condition Codes]] | the `cc` in `jcc`/`setcc`/`cmovcc`: the full table, signed vs unsigned |
| [[Addressing Modes]] | `[base + index*scale + disp]`, RIP-relative, what cannot be encoded |
| [[Operand Sizes and Zero Extension]] | 8/16/32/64-bit operands; why writing `eax` clears the top of `rax` |
| [[CPU Feature Detection]] | CPUID and XGETBV: is AVX2 / BMI2 / POPCNT available? |
| [[Privileged Instructions]] | what kills a user program with SIGSEGV, and why |
| [[Instruction Performance Basics]] | latency, throughput, dependency chains, branches, caches, measuring |
| [[Registers and Calling Conventions]] | the registers themselves and the ABI |
| [[NASM Language Guide]] | the assembler's side: syntax, directives, macros |

## General-purpose instructions

### Data movement
| Note | Does |
|---|---|
| [[MOV]] | copy register/memory/immediate; `movabs` for 64-bit immediates and absolute addresses |
| [[MOVZX]] | load 8/16 bits and zero-extend |
| [[MOVSX]] | load 8/16 bits and sign-extend |
| [[MOVSXD]] | sign-extend 32 bits to 64 |
| [[LEA]] | compute an address (or `a + b*k + c`) without touching memory or flags |
| [[XCHG]] | swap two operands; with memory it is atomic |
| [[BSWAP]] | reverse the byte order of a register (endianness) |
| [[MOVBE]] | load/store with byte swap |
| [[CMOVcc]] | conditional move, branch-free selection |

### Arithmetic
| Note | Does |
|---|---|
| [[ADD]] | add |
| [[ADC]] | add with carry (multi-word arithmetic) |
| [[SUB]] | subtract |
| [[SBB]] | subtract with borrow |
| [[INC]] | add 1 (CF unchanged) |
| [[DEC]] | subtract 1 (CF unchanged) |
| [[NEG]] | two's-complement negate |
| [[CMP]] | subtract for the flags only |
| [[MUL]] | unsigned multiply into `rdx:rax` |
| [[IMUL]] | signed multiply; 2- and 3-operand forms |
| [[DIV]] | unsigned divide `rdx:rax` |
| [[IDIV]] | signed divide |
| [[CDQE]] | sign-extend within `rax`: `cbw`, `cwde`, `cdqe` |
| [[CQO]] | sign-extend `rax` into `rdx` before `idiv`: `cwd`, `cdq`, `cqo` |
| [[ADCX]] | add with carry using only CF (`adcx`) or only OF (`adox`): ADX |

### Logic and bits
| Note | Does |
|---|---|
| [[AND]] | bitwise and |
| [[OR]] | bitwise or |
| [[XOR]] | bitwise exclusive or; `xor eax, eax` zeroes |
| [[NOT]] | bitwise complement (no flags) |
| [[TEST]] | `and` for the flags only |
| [[SHL]] | shift left (`sal` is the same instruction) |
| [[SHR]] | logical shift right (unsigned) |
| [[SAR]] | arithmetic shift right (signed) |
| [[ROL]] | rotate left |
| [[ROR]] | rotate right |
| [[RCL]] | rotate left through carry |
| [[RCR]] | rotate right through carry |
| [[SHLD]] | double-precision shift left |
| [[SHRD]] | double-precision shift right |
| [[BT]] | copy one bit into CF |
| [[BTS]] | test and set a bit |
| [[BTR]] | test and reset a bit |
| [[BTC]] | test and complement a bit |
| [[BSF]] | index of the lowest set bit |
| [[BSR]] | index of the highest set bit |
| [[LZCNT]] | count leading zero bits (ABM/LZCNT) |
| [[TZCNT]] | count trailing zero bits (BMI1) |
| [[POPCNT]] | count set bits |
| [[BMI1 and BMI2]] | `andn`, `bextr`, `blsi`, `blsmsk`, `blsr`, `bzhi`, `pdep`, `pext`, `rorx`, `sarx`, `shlx`, `shrx`, `mulx` |

### Control flow
| Note | Does |
|---|---|
| [[JMP]] | unconditional jump; indirect jumps and jump tables |
| [[Jcc]] | conditional jump on the flags |
| [[CALL]] | push the return address and jump |
| [[RET]] | pop the return address and jump; `ret imm16` |
| [[LOOP]] | `dec rcx` and jump, flags untouched (`loope`, `loopne`) |
| [[JRCXZ]] | jump if `rcx` is zero (`jecxz`) |
| [[SETcc]] | set a byte to 0/1 from a condition |

### Stack
| Note | Does |
|---|---|
| [[PUSH]] | push 8 bytes; immediates are sign-extended |
| [[POP]] | pop 8 bytes |
| [[ENTER]] | build a stack frame (slow; rarely used) |
| [[LEAVE]] | tear down a stack frame |
| [[PUSHF]] | push / pop RFLAGS (`popf`, `pushfq`, `popfq`) |

### Flags
| Note | Does |
|---|---|
| [[LAHF]] | low flag byte to/from `ah` (`sahf`) |
| [[CLC]] | clear / set / complement CF (`stc`, `cmc`) |
| [[CLD]] | clear / set the direction flag (`std`) |

### Strings
| Note | Does |
|---|---|
| [[MOVS]] | copy `[rsi]` to `[rdi]` (`movsb`/`w`/`d`/`q`) |
| [[STOS]] | store the accumulator at `[rdi]` |
| [[LODS]] | load `[rsi]` into the accumulator |
| [[CMPS]] | compare `[rsi]` with `[rdi]` |
| [[SCAS]] | compare the accumulator with `[rdi]` |
| [[REP]] | repeat prefixes `rep`, `repe`, `repne`; fast strings |

### Atomics and memory ordering
| Note | Does |
|---|---|
| [[LOCK]] | make a read-modify-write atomic |
| [[XADD]] | atomic fetch-and-add |
| [[CMPXCHG]] | compare-and-swap |
| [[CMPXCHG16B]] | 16-byte (and 8-byte) compare-and-swap |
| [[MFENCE]] | memory fences (`lfence`, `sfence`) and the x86 memory model |
| [[PAUSE]] | spin-wait hint; spinlock example |

### System and miscellaneous
| Note | Does |
|---|---|
| [[SYSCALL]] | enter the Linux kernel; clobbers `rcx`, `r11` |
| [[NOP]] | do nothing; multi-byte NOPs for alignment |
| [[INT3]] | breakpoint (SIGTRAP) |
| [[UD2]] | guaranteed invalid opcode (SIGILL) |
| [[CPUID]] | identify the CPU and its features |
| [[RDTSC]] | read the time-stamp counter (`rdtscp`) |
| [[XGETBV]] | read XCR0: which register sets the OS saves (AVX check) |
| [[RDRAND]] | hardware random numbers (`rdseed`) |
| [[CRC32]] | CRC-32C (Castagnoli) checksum step |

## Floating point and SIMD

### Family overviews
| Note | Covers |
|---|---|
| [[SSE and SSE2 Overview]] | the `xmm` registers, data types, which extension added what |
| [[Scalar Floating-Point Arithmetic]] | one `double`/`float` at a time: `addsd`, `mulss`, … |
| [[Floating-Point Comparisons]] | `comisd`/`ucomisd`, `cmpsd` predicates, NaN handling |
| [[Conversion Instructions]] | integer ↔ float ↔ double |
| [[SSE Data Movement]] | loads, stores, moves between `xmm` and general registers, non-temporal stores |
| [[Packed Floating-Point Arithmetic]] | 4 floats / 2 doubles at once |
| [[SSE Integer Instructions]] | packed integer add, compare, shift, multiply, min/max |
| [[Shuffles and Unpacks]] | rearranging lanes |
| [[AVX and AVX2]] | 256-bit `ymm`, VEX three-operand forms, gathers |
| [[FMA Instructions]] | fused multiply-add |
| [[AVX-512 Overview]] | `zmm`, mask registers, EVEX (not available on this machine) |
| [[x87 FPU]] | the legacy stack-based floating-point unit, 80-bit extended precision |

### Instruction notes
| Note | Does |
|---|---|
| [[MOVSD]] | move a scalar double (SSE2; not the string `movsd`) |
| [[MOVSS]] | move a scalar float |
| [[MOVAPS]] | move aligned packed data (`movapd`) |
| [[MOVUPS]] | move unaligned packed data (`movupd`) |
| [[MOVDQA]] | move aligned 128-bit integer data |
| [[MOVDQU]] | move unaligned 128-bit integer data |
| [[MOVQ]] | move 64 bits between general and `xmm` registers (`movd` for 32) |
| [[ADDSD]] | scalar add (`addss`) |
| [[SUBSD]] | scalar subtract (`subss`) |
| [[MULSD]] | scalar multiply (`mulss`) |
| [[DIVSD]] | scalar divide (`divss`) |
| [[SQRTSD]] | scalar square root (`sqrtss`) |
| [[MINSD]] | scalar min/max (`maxsd`, `minss`, `maxss`) |
| [[COMISD]] | compare scalars into the flags (`ucomisd`, `comiss`, `ucomiss`) |
| [[CVTSI2SD]] | integer to double/float (`cvtsi2ss`) |
| [[CVTTSD2SI]] | double/float to integer, truncating or rounding (`cvtsd2si`, …) |
| [[CVTSD2SS]] | double ↔ float (`cvtss2sd`) |
| [[ROUNDSD]] | round to integer value in floating point (`roundss`, SSE4.1) |
| [[XORPS]] | bitwise logic on floating-point registers (`andps`, `orps`, `andnps`, `…pd`) |
| [[PXOR]] | bitwise logic on packed integers (`pand`, `por`, `pandn`) |
| [[PADDD]] | packed integer add/subtract (`paddb`…`psubq`) |
| [[PCMPEQB]] | packed integer compare to masks (`pcmpeq*`, `pcmpgt*`) |
| [[PMOVMSKB]] | gather sign bits into a general register (`movmskps`, `movmskpd`) |
| [[PSHUFB]] | byte shuffle by table (SSSE3) |
| [[PSHUFD]] | dword shuffle by immediate |
| [[PSADBW]] | sums of absolute byte differences; adding up bytes |
| [[PMAXSD]] | packed integer min/max (`pminub`, `pmaxsw`, …) |
| [[VPBROADCASTB]] | one element to every lane (`vpbroadcastd`, `vbroadcastss`, …; AVX2) |
| [[ADDPS]] | packed float/double arithmetic (`addpd`, `subps`, `mulps`, `divps`, …) |
| [[SHUFPS]] | shuffle floats/doubles from two sources (`shufpd`) |
| [[MOVHLPS]] | move the high two floats to the low two (`movlhps`) |
| [[HADDPS]] | horizontal add of neighbours (`haddpd`, `phaddd`, …) |
| [[VZEROUPPER]] | clear the upper halves of `ymm` registers before SSE code |

## Other instructions you may meet
These have no note of their own. Most are either rarely needed, invalid in 64-bit mode, or system-level. Extensions in parentheses.

| Instruction | What it does | Status in a 64-bit Linux program |
|---|---|---|
| `xlat` / `xlatb` | `al = [rbx + al]` (unsigned `al`): table lookup | valid but slow; `movzx eax, byte [rbx + rax]` does the same when `rax` holds just the index |
| `cmpxchg8b` | 8-byte compare-and-swap | valid; see [[CMPXCHG16B]] |
| `bound` | check an index against bounds | **invalid** in 64-bit mode (`#UD`) |
| `aaa`, `aas`, `aam`, `aad`, `daa`, `das` | BCD (decimal) adjust | **invalid** in 64-bit mode |
| `into` | interrupt on overflow | **invalid** in 64-bit mode (NASM: `instruction not supported in 64-bit mode`) |
| `pusha`/`popa`, `pushad`/`popad` | push/pop all registers | **invalid** in 64-bit mode |
| `les`, `lds` | load far pointer | **invalid** in 64-bit mode |
| `arpl` | adjust RPL | **invalid** (the opcode is `movsxd` in 64-bit mode) |
| `cwd`/`cdq`/`cqo`, `cbw`/`cwde`/`cdqe` | sign extension within `rax`/`rdx` | valid; see [[CQO]], [[CDQE]] |
| `bsf`/`bsr`, `lzcnt`/`tzcnt` | bit scans | valid; see [[BSF]], [[LZCNT]] |
| `prefetcht0`, `prefetcht1`, `prefetcht2`, `prefetchnta` | hint: bring a cache line closer (SSE) | valid; never faults, even on an invalid address (checked with address 0) |
| `prefetchw` | prefetch with intent to write (3DNow!/PRFCHW) | valid on this CPU |
| `clflush`, `clflushopt`, `clwb` | write back / evict a cache line | valid in user mode |
| `movnti` | non-temporal store of a general register (SSE2) | valid; order with `sfence` ([[MFENCE]]) |
| `xsave`, `xrstor`, `xsaveopt`, `xsavec` | save/restore extended register state | valid; used by context-switch code |
| `fxsave`, `fxrstor` | save/restore x87+SSE state | valid |
| `rdpid` | read `TSC_AUX` (CPU number) | valid on this CPU; see [[RDTSC]] |
| `rdpmc` | read a performance counter | faults unless the OS allows it (`SIGSEGV` here) |
| `rdfsbase`, `wrfsbase`, `rdgsbase`, `wrgsbase` | read/write the FS/GS base (FSGSBASE) | valid when the kernel enables it (Linux 5.9+) |
| `endbr64` | CET indirect-branch target marker | a NOP unless CET is enabled; see [[NOP]] |
| `lar`, `lsl`, `verr`, `verw` | inspect segment descriptors | valid but of no use on Linux |
| `sgdt`, `sidt`, `sldt`, `smsw`, `str` | store system registers | on CPUs with UMIP (this one) the kernel emulates them with dummy values; no use |
| `movzx r64, r/m32` | does not exist | use `movsxd` / a plain 32-bit `mov` ([[MOVSXD]], [[Operand Sizes and Zero Extension]]) |
| `int n` | software interrupt | `int 0x80` is the 32-bit syscall ABI (do not use); see [[SYSCALL]] |
| `sysenter`, `sysexit`, `sysret`, `iretq` | system call / return mechanics | kernel side; `sysret` faults in user mode |
| `hlt`, `cli`, `sti`, `in`, `out`, `lgdt`, `lidt`, `mov cr*`, `rdmsr`, `wrmsr`, `invlpg`, `wbinvd` | system control | **privileged**: `SIGSEGV`; see [[Privileged Instructions]] |
| `monitor`/`mwait` | wait for a write to a cache line | not enabled for user mode: `SIGILL` here |
| `monitorx`/`mwaitx` (AMD), `umonitor`/`umwait`/`tpause` (Intel WAITPKG) | the user-mode versions | `monitorx`/`mwaitx` run on this CPU |
| `clzero` | zero a cache line (AMD) | valid on this CPU |
| `aesenc`, `aesdec`, `aeskeygenassist`, … | AES rounds (AES-NI) | valid on this CPU; see [[SSE Integer Instructions]] |
| `sha1rnds4`, `sha256rnds2`, … | SHA acceleration (SHA-NI) | valid on this CPU |
| `pclmulqdq` | carry-less multiply (CLMUL) | valid on this CPU |
| `vcvtph2ps`, `vcvtps2ph` | half-precision conversion (F16C) | valid on this CPU; see [[Conversion Instructions]] |
| `ldmxcsr`, `stmxcsr` | load/store the SSE control/status register | valid; see [[SSE and SSE2 Overview]] |
| x87 instructions (`fld`, `fadd`, `fstp`, …) | legacy floating point | valid; see [[x87 FPU]] |
| MMX instructions (`paddb mm0, mm1`, `emms`) | 64-bit SIMD on `mm` registers | valid but obsolete; use SSE2 |

## See also
- [[NASM Language Guide]]
- [[Registers and Calling Conventions]]
- [[Doubles and SSE Registers]]
- [[Glossary]]
- [[proc.inc]]: functions and `.if`/`.while`, built from `call`, `ret`, `cmp` and `jcc`
