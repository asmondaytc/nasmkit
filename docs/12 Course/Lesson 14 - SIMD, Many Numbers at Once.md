---
tags: [course, lesson]
---
# Lesson 14 - SIMD, Many Numbers at Once

**Goal:** make loops several times faster by working on 16 or 32 bytes per instruction: the SSE2 and AVX2 vector instructions. Choose the best version at run time, measure the gain, and never read memory that is not yours.

**You need:** [[Lesson 05 - Arrays and Strings]] (walking arrays, strings by hand) and [[Lesson 11 - Calling C and Floating Point]] (the `xmm` registers, `movsd`, `addsd`).

The programs are in `course/14-simd/`. They are `_start` programs: no C library needed.

**Why this lesson?** Compilers are good at ordinary code, and most of the time you will not beat them by writing assembly. Vector code is the exception that is still common today: searching and counting bytes, parsing, checksums, pixel and audio loops. C compilers vectorise only simple loops, and give up on loops that stop early (`strlen`, `memchr`) or that need tricks such as the byte counters in section 6. glibc's fast string functions are hand-written assembly for exactly this reason.

## 1. One instruction, many numbers

In lesson 11 an `xmm` register held one double. It is really 128 bits (16 bytes), and the instruction decides how to cut it into **lanes**:

| Instruction | Lanes | Each lane |
|---|---|---|
| `paddb` | 16 | byte |
| `paddw` | 8 | 16-bit word |
| `paddd` | 4 | 32-bit dword |
| `paddq` | 2 | 64-bit qword |
| `addps` | 4 | float (32-bit) |
| `addpd` | 2 | double (64-bit) |

The `p` at the front ("packed integer") or the `ps`/`pd` at the end ("packed single/double") means *every lane*. The scalar forms `addss` and `addsd` (lesson 11) change only lane 0 and leave the others alone. With AVX the same registers grow to 256 bits, called `ymm0`–`ymm15` (`xmm0` is the low half of `ymm0`), and the instructions get a `v` and three operands: `vpaddd ymm0, ymm1, ymm2` adds eight dwords.

```nasm
; lanes.asm - lesson 14: one instruction, many numbers (packed vs scalar)
; An xmm register is 16 bytes. The instruction decides how to cut it into
; lanes: 4 dwords (paddd), 16 bytes (paddb), 4 floats (addps) ...
%include "fmt.inc"

section .data
align 16
ints_a:   dd 1, 2, 3, 4
ints_b:   dd 10, 20, 30, 40
bytes_a:  db 250, 251, 252, 253, 254, 255, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9
tens:     times 16 db 10
floats_a: dd 1.5, 2.5, 3.5, 4.5
floats_b: dd 0.25, 0.25, 0.25, 0.25

section .bss
alignb 16
out:      resb 16                       ; a register is stored here to print it

section .text
global _start

; show4d LABEL - print the 4 dwords at out (signed)
%macro show4d 1
    movsxd rax, dword [out]
    movsxd rbx, dword [out + 4]
    movsxd r12, dword [out + 8]
    movsxd r13, dword [out + 12]
    print "%-8s {%d, %d, %d, %d}\n", %1, rax, rbx, r12, r13
%endmacro

; show4f LABEL - print the 4 floats at out (each widened to a double)
%macro show4f 1
    cvtss2sd xmm0, [out]
    movq rax, xmm0
    cvtss2sd xmm0, [out + 4]
    movq rbx, xmm0
    cvtss2sd xmm0, [out + 8]
    movq r12, xmm0
    cvtss2sd xmm0, [out + 12]
    movq r13, xmm0
    print "%-8s {%.2f, %.2f, %.2f, %.2f}\n", %1, rax, rbx, r12, r13
%endmacro

_start:
    ; four 32-bit additions in one instruction
    movdqa xmm0, [ints_a]               ; aligned load: address % 16 == 0
    paddd xmm0, [ints_b]                ; {1+10, 2+20, 3+30, 4+40}
    movdqa [out], xmm0
    show4d "paddd"

    ; the same 16 bytes seen as 16 byte lanes: each wraps on its own
    movdqu xmm1, [bytes_a]              ; unaligned load works anywhere
    movdqa xmm2, xmm1
    paddb xmm1, [tens]                  ; 250+10 = 260 -> 4: no carry to the next lane
    paddusb xmm2, [tens]                ; unsigned saturation: stops at 255
    movdqa [out], xmm1
    print "paddb  "
    call show16
    movdqa [out], xmm2
    print "paddusb"
    call show16

    ; packed (ps) changes all four floats, scalar (ss) only lane 0
    movaps xmm3, [floats_a]
    movaps xmm4, xmm3
    addps xmm3, [floats_b]
    movaps [out], xmm3
    show4f "addps"
    addss xmm4, [floats_b]
    movaps [out], xmm4
    show4f "addss"
    movaps xmm5, [floats_a]
    mulps xmm5, xmm5                    ; each lane squared
    movaps [out], xmm5
    show4f "mulps"
    sys_exit 0

; show16 - print the 16 bytes at out as unsigned numbers
show16:
    xor ebx, ebx
.next:
    movzx eax, byte [out + rbx]
    print " %u", rax
    inc ebx
    cmp ebx, 16
    jb .next
    print "\n"
    ret
```

```text
paddd    {11, 22, 33, 44}
paddb   4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19
paddusb 255 255 255 255 255 255 10 11 12 13 14 15 16 17 18 19
addps    {1.75, 2.75, 3.75, 4.75}
addss    {1.75, 2.50, 3.50, 4.50}
mulps    {2.25, 6.25, 12.25, 20.25}
```

- **Lanes do not carry into each other.** 250 + 10 in a byte lane is 4 (260 − 256), and the next lane does not see a carry. `paddusb` ("unsigned saturation") stops at 255 instead, which is what you want for brightness values.
- **Loads.** `movdqa` and `movaps` ("aligned") need an address that is a multiple of 16, or the program dies with `SIGSEGV`. `movdqu` and `movups` ("unaligned") accept any address and on CPUs since about 2010 are as fast when the data happens to be aligned. A legacy SSE instruction with a memory operand, like `paddd xmm0, [ints_b]`, also needs 16-byte alignment: hence the `align 16` in `.data` (and `alignb 16` in `.bss`). The VEX forms (`vpaddd xmm0, xmm0, [mem]`) accept any address.
- `movdqa`/`movdqu` are the integer spelling, `movaps`/`movups` the float spelling; both move 16 bytes. Use the one that matches the instructions around it.
- `print` cannot show a float directly: `cvtss2sd` widens each one to a double first.

## 2. Compare 16 bytes, get 16 bits

Most text work is "find this byte". `pcmpeqb` compares 16 pairs of bytes and writes `0xFF` into each lane where they are equal and `0x00` elsewhere. That mask is still in a vector register; `pmovmskb` collects the top bit of each of the 16 bytes into a normal register, bit *i* for byte *i*. Then `test`, `bsf` and friends do the rest.

```nasm
; find.asm - lesson 14: compare 16 bytes at once, turn the result into bits
; pcmpeqb writes 0xFF into every byte lane that matches, 0x00 elsewhere;
; pmovmskb collects the top bit of each lane into an ordinary register.
%include "fmt.inc"

section .data
text: db "hello, world! ok"             ; exactly 16 bytes, no NUL needed

section .bss
alignb 16
out:  resb 16

section .text
global _start

_start:
    ; 1. broadcast 'o' to all 16 lanes
    mov eax, 'o'
    imul eax, eax, 0x01010101           ; 'o' in each of the 4 bytes of eax
    movd xmm1, eax                      ; into lane 0 (a dword)
    pshufd xmm1, xmm1, 0                ; dword 0 copied to all 4 dwords

    ; 2. compare: a mask of 0xFF / 0x00 bytes
    movdqu xmm0, [text]
    pcmpeqb xmm0, xmm1
    movdqa [out], xmm0
    pmovmskb r12d, xmm0                 ; (see 3.; now, before print changes xmm0)
    print "mask bytes:"
    xor ebx, ebx
.byte:
    movzx eax, byte [out + rbx]
    print " %02x", rax
    inc ebx
    cmp ebx, 16
    jb .byte
    print "\n"

    ; 3. one bit per lane: bit i = byte i matched (pmovmskb, above)
    mov ebx, r12d
    print "pmovmskb:   %016b (bit 0 is on the right)\n", rbx

    ; 4. walk the set bits: bsf finds the lowest, and x & (x-1) clears it
    print "'o' at:"
.next:
    test ebx, ebx
    jz .done
    bsf eax, ebx                        ; index of the lowest set bit
    print " %d", rax
    lea eax, [rbx - 1]
    and ebx, eax                        ; clear that bit
    jmp .next
.done:
    print "\n"
    sys_exit 0
```

```text
mask bytes: 00 00 00 00 ff 00 00 00 ff 00 00 00 00 00 ff 00
pmovmskb:   0100000100010000 (bit 0 is on the right)
'o' at: 4 8 14
```

- **Broadcast.** To compare with one byte, every lane must hold it. `imul eax, eax, 0x01010101` copies the byte into the four bytes of `eax`, `movd` puts that dword into lane 0, and `pshufd xmm1, xmm1, 0` copies dword 0 into all four dwords. (SSSE3's [[PSHUFB]] with a zero register, or AVX2's [[VPBROADCASTB]], do it in one instruction.)
- **Bit 0 is byte 0.** Printed as a binary number, the mask reads right to left: byte 4 (`o` in "hello") is bit 4.
- **Walking the matches.** `bsf` gives the lowest set bit; `x & (x - 1)` clears it. The loop runs once per match, not once per byte.

## 3. Loops: vector part, tail, horizontal sum

A real array is rarely a multiple of 4 (or 16) elements long. The usual shape of a vector loop has three parts:

1. **The vector loop** handles 4 elements per step, as long as at least 4 are left. Each lane keeps its own running total: lane 0 adds elements 0, 4, 8 …, lane 1 adds 1, 5, 9 …
2. **The horizontal sum** adds the four lanes together once, after the loop.
3. **The tail** adds the last 0–3 elements one at a time with ordinary instructions.

```nasm
; sum.asm - lesson 14: add up an int32 array four at a time
; The main loop handles 4 elements per step; a scalar loop does the last
; 0-3 ("the tail"); a horizontal sum adds the 4 lanes at the end.
%include "fmt.inc"

COUNT equ 103                           ; not a multiple of 4, on purpose

section .bss
numbers: resd COUNT

section .text
global _start

_start:
    ; fill: numbers[i] = i * 7 - 300
    xor ecx, ecx
.fill:
    imul eax, ecx, 7
    sub eax, 300
    mov [numbers + rcx*4], eax
    inc ecx
    cmp ecx, COUNT
    jb .fill

    ; --- scalar: one element per step ---
    xor eax, eax
    xor ecx, ecx
.scalar:
    add eax, [numbers + rcx*4]
    inc ecx
    cmp ecx, COUNT
    jb .scalar
    movsxd rbx, eax
    print "scalar sum: %d\n", rbx

    ; --- SSE2: four lanes, each a running sum ---
    pxor xmm0, xmm0                     ; {0, 0, 0, 0}
    xor ecx, ecx
    mov edx, COUNT & ~3                 ; elements the vector loop handles: 100
.vector:
    cmp ecx, edx
    jae .horizontal
    movdqu xmm1, [numbers + rcx*4]      ; 4 elements (any alignment)
    paddd xmm0, xmm1                    ; lane j collects elements j, j+4, j+8 ...
    add ecx, 4
    jmp .vector
.horizontal:
    ; {a, b, c, d} -> a+b+c+d
    pshufd xmm1, xmm0, 0x4E             ; {c, d, a, b}: swap the 64-bit halves
    paddd xmm0, xmm1                    ; {a+c, b+d, c+a, d+b}
    pshufd xmm1, xmm0, 0xB1             ; swap neighbours: {b+d, a+c, ...}
    paddd xmm0, xmm1                    ; every lane = a+b+c+d
    movd eax, xmm0                      ; lane 0 to eax
.tail:                                  ; the last COUNT % 4 elements
    cmp ecx, COUNT
    jae .done
    add eax, [numbers + rcx*4]
    inc ecx
    jmp .tail
.done:
    movsxd rbx, eax
    print "SSE2 sum:   %d\n", rbx
    sys_exit 0
```

```text
scalar sum: 5871
SSE2 sum:   5871
```

The horizontal sum uses [[PSHUFD]], which builds a register from any four dwords of another: `0x4E` (binary `01 00 11 10`) picks dwords 2, 3, 0, 1, swapping the two halves; `0xB1` (`10 11 00 01`) swaps neighbours. Two shuffles and two adds put the total in every lane, and `movd eax, xmm0` takes lane 0.

The same with floats: `mulps` multiplies four pairs, `addps` adds them to four partial sums.

```nasm
; dot.asm - lesson 14: dot product of two float arrays with mulps/addps
; x . y = x0*y0 + x1*y1 + ...  Four products and four additions per step.
%include "fmt.inc"

section .data
xs: dd 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0
N   equ ($ - xs) / 4                    ; 10 floats
ys: dd 0.5, 0.5, 0.5, 0.5, 1.0, 1.0, 1.0, 1.0, 2.0, -3.0

section .text
global _start

_start:
    xorps xmm0, xmm0                    ; four partial sums
    xor ecx, ecx
.vector:
    lea eax, [ecx + 4]
    cmp eax, N
    ja .horizontal                      ; fewer than 4 left
    movups xmm1, [xs + rcx*4]
    movups xmm2, [ys + rcx*4]
    mulps xmm1, xmm2                    ; four products
    addps xmm0, xmm1                    ; added to the four partial sums
    add ecx, 4
    jmp .vector
.horizontal:                            ; xmm0 = {s0, s1, s2, s3}
    movhlps xmm1, xmm0                  ; xmm1 low half = {s2, s3}
    addps xmm0, xmm1                    ; lanes 0, 1: {s0+s2, s1+s3}
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x55             ; lane 1 into every lane
    addss xmm0, xmm1                    ; lane 0 = s0+s1+s2+s3
.tail:                                  ; scalar: the last N % 4 elements
    cmp ecx, N
    jae .done
    movss xmm1, [xs + rcx*4]
    mulss xmm1, [ys + rcx*4]
    addss xmm0, xmm1
    inc ecx
    jmp .tail
.done:
    cvtss2sd xmm0, xmm0                 ; print takes doubles
    movq rax, xmm0
    print "dot = %.2f\n", rax
    sys_exit 0
```

```text
dot = 19.00
```

For floats the horizontal sum uses `movhlps` (copy the high two floats to the low two) and `shufps` ([[SHUFPS]]). `haddps` (SSE3) adds neighbours in one instruction, but it is slower than these two steps on most CPUs; do the horizontal part once, outside the loop, and it does not matter much either way. See [[MOVHLPS]] and [[HADDPS]].

## 4. Changing bytes without a branch per byte

Vector code avoids `if` inside the loop. Instead it computes a mask with a compare and uses it to choose: `pand` keeps the lanes where the mask is `0xFF`. Uppercasing ASCII means "subtract 0x20 where the byte is between `a` and `z`":

```nasm
; upper.asm - lesson 14: change a whole buffer, 16 bytes per step + a tail
; Uppercase ASCII letters: where 'a' <= byte <= 'z', subtract 0x20.
; No branch per byte: a compare builds a mask, the mask selects the bytes.
%include "str.inc"
%include "fmt.inc"

section .data
text:  db "Hello, SIMD world! sixteen bytes per step, then a short tail.", 0
LEN    equ $ - text - 1                 ; 61 bytes: 3 full steps + 13
copy:  times LEN + 1 db 0

align 16
below_a: times 16 db 'a' - 1            ; 0x60
above_z: times 16 db 'z' + 1            ; 0x7B
case:    times 16 db 0x20               ; 'a' - 'A'

section .text
global _start

_start:
    mem_copy copy, text, LEN + 1        ; for the check at the end
    movdqa xmm5, [below_a]
    movdqa xmm6, [above_z]
    movdqa xmm7, [case]
    xor ecx, ecx
.vector:
    lea eax, [ecx + 16]
    cmp eax, LEN
    ja .tail                            ; fewer than 16 bytes left
    movdqu xmm0, [text + rcx]
    movdqa xmm1, xmm0
    pcmpgtb xmm1, xmm5                  ; byte > 'a'-1 ?  (signed compare:
    movdqa xmm2, xmm6                   ;  bytes >= 0x80 count as negative,
    pcmpgtb xmm2, xmm0                  ;  so they are never letters) 'z'+1 > byte ?
    pand xmm1, xmm2                     ; 0xFF exactly on the lowercase letters
    pand xmm1, xmm7                     ; 0x20 there, 0 elsewhere
    psubb xmm0, xmm1                    ; letters - 0x20, everything else - 0
    movdqu [text + rcx], xmm0
    add ecx, 16
    jmp .vector
.tail:                                  ; the last LEN % 16 bytes, one by one
    cmp ecx, LEN
    jae .done
    mov al, [text + rcx]
    cmp al, 'a'
    jb .keep
    cmp al, 'z'
    ja .keep
    sub al, 0x20
    mov [text + rcx], al
.keep:
    inc ecx
    jmp .tail
.done:
    print "%s\n", text
    str_upper copy                      ; the library's byte-at-a-time version
    str_eq copy, text
    .if rax == 1
        print "same as str_upper: yes\n"
    .else
        print "same as str_upper: NO\n"
    .endif
    sys_exit 0
```

```text
HELLO, SIMD WORLD! SIXTEEN BYTES PER STEP, THEN A SHORT TAIL.
same as str_upper: yes
```

- `pcmpgtb` is a **signed** "greater than" (there is no unsigned one and no "less than"; swap the operands for that). Bytes from `0x80` up are negative as signed numbers, so UTF-8 bytes are never mistaken for letters: lucky here, and worth checking every time you use it.
- The result is written back with `movdqu`. The tail does the last 13 bytes with the byte-at-a-time code from lesson 5.

## 5. Does this CPU have AVX2?

Every x86-64 CPU has SSE2, so the programs so far run everywhere. AVX2 (2013 and later: Intel Haswell, AMD Zen) doubles the width to 32 bytes, but an older CPU stops the program with `SIGILL` ("illegal instruction") when it meets one. A program that wants AVX2 and still runs everywhere asks the CPU first, with [[CPUID]]:

- `cpuid` with `eax` = 1 returns feature bits in `ecx` and `edx`; with `eax` = 7, `ecx` = 0 more bits in `ebx`. AVX2 is leaf 7 `ebx` bit 5. Leaf 0 tells the highest leaf there is.
- For AVX and later the **operating system** must also save the `ymm` registers when it switches between programs. Leaf 1 `ecx` bit 27 (OSXSAVE) says the `xgetbv` instruction may be used; `xgetbv` with `ecx` = 0 reads XCR0, whose bits 1 and 2 must both be set. See [[CPU Feature Detection]] and [[XGETBV]].
- `cpuid` overwrites `rbx`, which callers expect to be kept: save it.

[[simd.inc]] does all of this once and remembers the answer: [[cpu_has]] `CPU_AVX2` gives `rax` = 1 or 0. The program below does it by hand and with the macro, then stores the address of the routine to use in a variable and calls through it:

```nasm
; cpu.asm - lesson 14: ask the CPU whether it has AVX2, then pick a version
; cpuid by hand first, then the simd.inc macro that does the same.
; The program prints the same lines on every x86-64 CPU: which version runs
; is decided at run time, and the versions must agree.
%include "simd.inc"
%include "fmt.inc"

COUNT equ 1003                          ; not a multiple of 4 or 8

section .bss
numbers:  resd COUNT
sum_impl: resq 1                        ; the chosen routine

section .text
global _start

; sum_sse2(rdi = array of int32, rsi = count) -> rax = the sum (sign-extended)
sum_sse2:
    pxor xmm0, xmm0
    xor ecx, ecx
.vector:
    lea rax, [rcx + 4]
    cmp rax, rsi
    ja .horizontal
    movdqu xmm1, [rdi + rcx*4]
    paddd xmm0, xmm1
    add rcx, 4
    jmp .vector
.horizontal:
    pshufd xmm1, xmm0, 0x4E
    paddd xmm0, xmm1
    pshufd xmm1, xmm0, 0xB1
    paddd xmm0, xmm1
    movd eax, xmm0
.tail:
    cmp rcx, rsi
    jae .done
    add eax, [rdi + rcx*4]
    inc rcx
    jmp .tail
.done:
    movsxd rax, eax
    ret

; sum_avx2: the same with eight lanes in a ymm register
sum_avx2:
    vpxor xmm0, xmm0, xmm0              ; a VEX write to xmm0 clears all of ymm0
    xor ecx, ecx
.vector:
    lea rax, [rcx + 8]
    cmp rax, rsi
    ja .horizontal
    vpaddd ymm0, ymm0, [rdi + rcx*4]    ; 8 int32 at once, any alignment
    add rcx, 8
    jmp .vector
.horizontal:
    vextracti128 xmm1, ymm0, 1          ; the upper 4 lanes
    vpaddd xmm0, xmm0, xmm1             ; 8 lanes -> 4
    vzeroupper                          ; done with ymm (see the lesson)
    pshufd xmm1, xmm0, 0x4E             ; then as in SSE2
    paddd xmm0, xmm1
    pshufd xmm1, xmm0, 0xB1
    paddd xmm0, xmm1
    movd eax, xmm0
.tail:
    cmp rcx, rsi
    jae .done
    add eax, [rdi + rcx*4]
    inc rcx
    jmp .tail
.done:
    movsxd rax, eax
    ret

; avx2_by_hand -> rax = 1 if AVX2 can be used, the long way
avx2_by_hand:
    push rbx                            ; cpuid writes ebx
    xor eax, eax
    cpuid                               ; eax = highest basic leaf
    cmp eax, 7
    jb .no
    mov eax, 1
    cpuid
    and ecx, (1 << 27) | (1 << 28)      ; OSXSAVE and AVX
    cmp ecx, (1 << 27) | (1 << 28)
    jne .no
    xor ecx, ecx
    xgetbv                              ; eax = XCR0: what the OS saves
    and eax, 6                          ; bit 1 xmm, bit 2 upper ymm
    cmp eax, 6
    jne .no
    mov eax, 7
    xor ecx, ecx
    cpuid
    bt ebx, 5                           ; leaf 7 EBX bit 5: AVX2
    jnc .no
    mov eax, 1
    pop rbx
    ret
.no:
    xor eax, eax
    pop rbx
    ret

_start:
    ; numbers[i] = i * 13 - 5000
    xor ecx, ecx
.fill:
    imul eax, ecx, 13
    sub eax, 5000
    mov [numbers + rcx*4], eax
    inc ecx
    cmp ecx, COUNT
    jb .fill

    call avx2_by_hand
    mov r12, rax
    cpu_has CPU_AVX2
    mov r13, rax
    .if r12 == r13
        print "cpuid by hand and cpu_has agree\n"
    .endif
    lea rax, [sum_sse2]                 ; SSE2: every x86-64 CPU has it
    .if r13 == 1
        lea rax, [sum_avx2]
    .endif
    mov [sum_impl], rax                 ; decided once, at start-up

    lea rdi, [numbers]
    mov esi, COUNT
    call [sum_impl]                     ; an indirect call through memory
    mov rbx, rax
    print "sum: %d\n", rbx

    lea rdi, [numbers]                  ; check against the SSE2 version
    mov esi, COUNT
    call sum_sse2
    .if rax == rbx
        print "the chosen version and the SSE2 version agree\n"
    .endif
    sys_exit 0
```

```text
cpuid by hand and cpu_has agree
sum: 1517539
the chosen version and the SSE2 version agree
```

- **Choose once.** `call [sum_impl]` is an indirect call through memory: as fast as a direct one when it goes to the same place every time. The test runs once at start-up, not in the loop.
- **VEX encoding.** `vpaddd ymm0, ymm0, [rdi + rcx*4]` has a separate destination, and its memory operand may have any alignment. A VEX instruction that writes an `xmm` register clears the upper half of the `ymm` register: `vpxor xmm0, xmm0, xmm0` zeroes all 256 bits.
- **[[VZEROUPPER]]** after the last `ymm` instruction, before any legacy SSE instruction or any call into other code. Without it, some CPUs slow every following SSE instruction down (or insert a costly state change): the code stays correct but loses much of what AVX gained.
- [[cpu_require]] `CPU_AVX2` is the short form for programs that need a feature: it stops with `error: this program needs a CPU with AVX2` instead of crashing with `SIGILL` later.

## 6. Measuring the gain

Is it worth it? Count one byte value in 64 KiB three ways: a plain loop (without a branch per byte, so it is not handicapped), SSE2 and AVX2. [[time_mono]] reads a clock in nanoseconds; each version runs 50 passes, 7 times, and the best time counts (the others were disturbed by something else on the machine).

```nasm
; speed.asm - lesson 14: how much faster is it? Count one byte value in a
; 64 KiB buffer with a plain loop, with SSE2 and (if the CPU has it) AVX2.
; Each is timed with time_mono, best of 7 runs of 50 passes.
; The output is a yes/no, so it is the same on every machine;
; run it as  ./build/speed -v  to see the times as well.
%include "simd.inc"
%include "time.inc"
%include "args.inc"
%include "fmt.inc"

SIZE   equ 65536                        ; a multiple of 32, fits in the L2 cache
PASSES equ 50
RUNS   equ 7

section .bss
alignb 32
buf:     resb SIZE
verbose: resq 1
best:    resq 3                         ; best time of plain, SSE2, AVX2
counts:  resq 3

section .text
global _start

; Each routine: rdi = buffer, rsi = size (a multiple of 32), dl = the byte;
; rax = how many bytes equal dl.

count_plain:                            ; no branch per byte: sete + add
    xor eax, eax
    xor ecx, ecx
.loop:
    xor r8d, r8d
    cmp [rdi + rcx], dl
    sete r8b                            ; 1 if equal
    add rax, r8
    inc rcx
    cmp rcx, rsi
    jb .loop
    ret

; SSE2: pcmpeqb gives 0xFF = -1 for a match, so psubb adds 1 to a byte
; counter per lane. A byte counter overflows after 255 steps, so every 255
; steps psadbw adds the 16 counters into two qwords and they start again.
count_sse2:
    movzx edx, dl
    imul edx, edx, 0x01010101
    movd xmm1, edx
    pshufd xmm1, xmm1, 0                ; the byte in all 16 lanes
    pxor xmm2, xmm2                     ; zero, for psadbw
    pxor xmm3, xmm3                     ; total: two qword sums
    xor ecx, ecx
.block:                                 ; up to 255 * 16 bytes
    pxor xmm4, xmm4                     ; 16 byte counters
    mov r8d, 255
.step:
    cmp rcx, rsi
    jae .flush
    movdqa xmm0, [rdi + rcx]            ; buf is 32-aligned, so aligned loads
    pcmpeqb xmm0, xmm1                  ; -1 where equal
    psubb xmm4, xmm0                    ; counter - (-1) = counter + 1
    add rcx, 16
    dec r8d
    jnz .step
.flush:
    psadbw xmm4, xmm2                   ; sum of |counter - 0| per 8 bytes
    paddq xmm3, xmm4
    cmp rcx, rsi
    jb .block
    pshufd xmm0, xmm3, 0x4E             ; add the two qwords
    paddq xmm0, xmm3
    movq rax, xmm0
    ret

; AVX2: the same with 32 lanes
count_avx2:
    movd xmm1, edx
    vpbroadcastb ymm1, xmm1
    vpxor xmm2, xmm2, xmm2
    vpxor xmm3, xmm3, xmm3
    xor ecx, ecx
.block:
    vpxor xmm4, xmm4, xmm4
    mov r8d, 255
.step:
    cmp rcx, rsi
    jae .flush
    vpcmpeqb ymm0, ymm1, [rdi + rcx]
    vpsubb ymm4, ymm4, ymm0
    add rcx, 32
    dec r8d
    jnz .step
.flush:
    vpsadbw ymm4, ymm4, ymm2            ; four qword sums
    vpaddq ymm3, ymm3, ymm4
    cmp rcx, rsi
    jb .block
    vextracti128 xmm0, ymm3, 1
    vpaddq xmm0, xmm0, xmm3
    vzeroupper
    pshufd xmm1, xmm0, 0x4E
    paddq xmm0, xmm1
    movq rax, xmm0
    ret

; time ROUTINE, SLOT - best of RUNS runs into best[SLOT], count into counts[SLOT]
%macro time 2
    mov rax, 0x7FFFFFFFFFFFFFFF          ; the largest signed number
    mov [best + %2*8], rax
    mov r12d, RUNS
%%run:
    time_mono
    mov r13, rax                        ; start
    mov r14d, PASSES
%%pass:
    lea rdi, [buf]
    mov esi, SIZE
    mov dl, 'e'
    call %1
    mov [counts + %2*8], rax
    dec r14d
    jnz %%pass
    time_mono
    sub rax, r13
    .if rax < qword [best + %2*8]
        mov [best + %2*8], rax
    .endif
    dec r12d
    jnz %%run
%endmacro

_start:
    args_init
    arg 1
    .if rax != 0
        mov qword [verbose], 1          ; any argument: show the times
    .endif
    ; fill with text-like bytes: letters from a simple random sequence
    mov eax, 12345
    xor ecx, ecx
.fill:
    imul eax, eax, 1103515245
    add eax, 12345
    mov edx, eax
    shr edx, 16
    and edx, 15
    add edx, 'a'                        ; 'a' .. 'p'
    mov [buf + rcx], dl
    inc ecx
    cmp ecx, SIZE
    jb .fill

    time count_plain, 0
    time count_sse2, 1
    mov rax, [counts + 8]
    mov [counts + 16], rax              ; if no AVX2, pretend it agreed
    cpu_has CPU_AVX2
    mov r15, rax
    .if r15 == 1
        time count_avx2, 2
    .endif

    mov rbx, [counts]
    .if rbx == qword [counts + 8] && rbx == qword [counts + 16]
        print "all versions count %d\n", rbx
    .else
        print "the versions disagree!\n"
    .endif
    ; plain time >= 3 * SSE2 time ?
    mov rax, [best + 8]
    imul rax, rax, 3
    .if rax <= qword [best]
        print "SSE2 at least 3 times faster than the plain loop: yes\n"
    .else
        print "SSE2 at least 3 times faster than the plain loop: no\n"
    .endif

    .if qword [verbose] == 1
        print "\ntimes for %d passes over %d bytes, best of %d runs:\n", PASSES, SIZE, RUNS
        mov rbx, [best]
        call show_time
        print "  plain loop %6d us\n", rax
        mov rbx, [best + 8]
        call show_time
        print "  SSE2       %6d us  (%d.%d times faster)\n", rax, rcx, rdx
        .if r15 == 1
            mov rbx, [best + 16]
            call show_time
            print "  AVX2       %6d us  (%d.%d times faster)\n", rax, rcx, rdx
        .endif
    .endif
    sys_exit 0

; show_time: rbx = nanoseconds -> rax = microseconds, rcx.rdx = best[0] / rbx
; (one decimal)
show_time:
    mov rax, [best]
    imul rax, rax, 10
    xor edx, edx
    div rbx                             ; ratio * 10
    xor edx, edx
    mov ecx, 10
    div rcx
    mov rcx, rax                        ; whole part
    push rdx                            ; tenths
    mov rax, rbx
    xor edx, edx
    mov r8d, 1000
    div r8                              ; ns -> us
    pop rdx
    ret
```

```text
all versions count 4082
SSE2 at least 3 times faster than the plain loop: yes
```

Run with any argument (`nk run speed.asm -- -v` builds it and passes the `-v`) it also shows the times; on the Ryzen 5 5600X this was written on:

```text
$ ./build/speed -v
all versions count 4082
SSE2 at least 3 times faster than the plain loop: yes

times for 50 passes over 65536 bytes, best of 7 runs:
  plain loop   1268 us
  SSE2           49 us  (25.5 times faster)
  AVX2           27 us  (45.5 times faster)
```

The program itself prints only "yes" or "no", so that its output is the same on every machine and `make test` can check it: a test that compares timings must leave a wide margin (here: "at least 3 times" for a gain of about 25).

**The counting trick.** `pcmpeqb` gives `0xFF` = −1 in each matching lane, so `psubb counters, mask` adds 1 to a per-lane byte counter: no `pmovmskb`, no bit counting. A byte counter overflows after 255, so every 255 steps [[PSADBW]] against zero adds the 16 counters into two 64-bit sums (it computes the sum of absolute differences of 8 bytes, and the absolute difference to 0 is the byte itself), and the counters start again.

**Why AVX2 is not twice SSE2 here.** The speed of a loop depends on more than its width: memory, how many instructions per step the CPU can start, and how much work happens outside the loop. Measure before you choose; the numbers above are from one machine.

## 7. Reading past the end, safely

A string ends with a 0 byte, and its length is unknown until you find it. A loop that loads 16 bytes at a time reads some bytes **after** the 0. Usually they are just other data. But if the string ends right before a page that is not mapped, the load touches that page and the program crashes, though the string was fine.

The way out: **aligned loads never cross a page boundary.** Memory is mapped in 4096-byte pages, and 4096 is a multiple of 16, so a 16-byte block that starts at a multiple of 16 lies inside one page. If a block contains even one byte of the string, the whole block is on a page that is mapped. So:

1. Round the start address down to a multiple of 16 and load that block with `movdqa`.
2. The bytes before the string start (0–15 of them) are not part of the string: shift their bits out of the `pmovmskb` mask (`shr edx, cl` with `cl` = address & 15).
3. Then load the following aligned blocks until one contains the 0.

nasmkit's [[strlen]] and [[str_chr]] work exactly like this (`lib/io.asm`, `lib/str.asm`); [[PMOVMSKB]] shows a complete SSE2 `strlen` tested against glibc on strings that end at the last byte before a forbidden page.

When the length is known, as for [[mem_eq]] or a `memchr`, there is no need to read past the end at all: use unaligned loads while 16 or more bytes are left, and the tail for the rest. That is exercise 4. The kit's [[mem_chr]], [[mem_rchr]], [[mem_count]] and [[mem_find]] (a byte sequence, also ignoring case with [[mem_find_nocase]]) are built this way, with an AVX2 and an SSE2 version chosen at the first call as in section 5.

## Exercises

1. **Count a byte.** Count how many times a byte value occurs in a buffer of any length, 16 bytes per step with `pcmpeqb`/`pmovmskb`, and check the answer against a plain loop. Use it to count the lines of a text (the newline bytes).
2. **The largest int32.** Find the largest signed dword in an array whose length is not a multiple of 4. SSE2 has no "max of dwords": build it from `pcmpgtd`, `pand`, `pandn`, `por`. If [[cpu_has]] `CPU_SSE41`, also try `pmaxsd` ([[PMAXSD]]) and check both give the same.
3. **Sum of floats.** Add up 1003 floats `(i + 1) / 1000` with `addps` (four partial sums, a horizontal sum, a tail) and also one at a time with `addss`. Print both and the sum computed in doubles. Why do the two float sums differ?
4. **A SIMD memchr.** Write `memchr16(buf, c, n)`: the address of the first byte `c` in `buf[0 .. n-1]`, or 0. Test it on blocks that end right before a page that may not be read (`sys_mmap` two pages, `sys_mprotect` the second to `PROT_NONE`): every length from 0 to 100, every letter. A version that reads one byte too far crashes.

## Solutions

### 1. Count a byte

```nasm
; sol1_count.asm - lesson 14, exercise 1: count one byte value in a buffer
; Here: how many lines (newline bytes) a text has, 16 bytes per step,
; checked against a plain loop.
%include "fmt.inc"

section .data
text:
    db "Tyger Tyger, burning bright,", 10
    db "In the forests of the night;", 10
    db "What immortal hand or eye,", 10
    db "Could frame thy fearful symmetry?", 10
    db 10
    db "In what distant deeps or skies.", 10
    db "Burnt the fire of thine eyes?", 10
    db "On what wings dare he aspire?", 10
    db "What the hand, dare seize the fire?", 10
LEN equ $ - text                        ; 248 bytes

section .text
global _start

; count16(rdi = buffer, rsi = length, edx = byte) -> rax = count
count16:
    imul edx, edx, 0x01010101           ; (edx holds just the byte: 0-255)
    movd xmm1, edx
    pshufd xmm1, xmm1, 0                ; the byte in all 16 lanes
    xor eax, eax
    xor ecx, ecx
.vector:
    lea r8, [rcx + 16]
    cmp r8, rsi
    ja .tail                            ; fewer than 16 left
    movdqu xmm0, [rdi + rcx]
    pcmpeqb xmm0, xmm1
    pmovmskb r9d, xmm0                  ; bit i = byte i matched
.bits:                                  ; add the number of set bits
    test r9d, r9d                       ; (popcnt r9d, r9d does this in one
    jz .next                            ;  instruction: check CPU_POPCNT)
    inc rax
    lea r10d, [r9 - 1]
    and r9d, r10d                       ; clear the lowest set bit
    jmp .bits
.next:
    add rcx, 16
    jmp .vector
.tail:
    movd r9d, xmm1                      ; the byte again (low 8 bits)
.tail_loop:
    cmp rcx, rsi
    jae .done
    cmp [rdi + rcx], r9b
    jne .skip
    inc rax
.skip:
    inc rcx
    jmp .tail_loop
.done:
    ret

_start:
    lea rdi, [text]
    mov esi, LEN
    mov edx, 10
    call count16
    mov rbx, rax
    xor r12d, r12d                      ; the plain loop, for comparison
    xor ecx, ecx
.plain:
    cmp byte [text + rcx], 10
    jne .no
    inc r12
.no:
    inc ecx
    cmp ecx, LEN
    jb .plain
    print "%d bytes, %d lines (plain loop: %d)\n", LEN, rbx, r12

    lea rdi, [text]                     ; and another byte
    mov esi, LEN
    mov edx, 'e'
    call count16
    print "letter e: %d times\n", rax
    sys_exit 0
```

```text
248 bytes, 9 lines (plain loop: 9)
letter e: 27 times
```

The vector part counts the bits of each 16-bit mask with the clear-the-lowest-bit loop from section 2. `popcnt r9d, r9d` ([[POPCNT]]) does that in one instruction; every CPU with AVX has it, but it is not part of the x86-64 baseline, so a program that uses it should check `cpu_has CPU_POPCNT`. Section 6's `psubb` counters are faster still for long buffers; the kit's [[mem_count]] uses them.

### 2. The largest int32

```nasm
; sol2_max.asm - lesson 14, exercise 2: the largest int32 in an array
; SSE2 has no "max of dwords" instruction: compare (pcmpgtd) and select
; with and/andn/or. SSE4.1 added pmaxsd; it is used when cpu_has says so.
%include "simd.inc"
%include "fmt.inc"

section .data
numbers: dd -40, 17, -3, 99, 0, 250, -7, 31, 249, -1000, 12, 5, 77, 8, 250
         dd -2147483648, 64, 180, 3, 9, -17, 1, 2, 3, 4, 5, 6, 7, 8, 1500, 600
         dd 33, -12, 0, 1499, 42, 7
COUNT    equ ($ - numbers) / 4          ; 37: not a multiple of 4

section .text
global _start

; max_sse2(rdi = array, rsi = count >= 4) -> rax = the largest (sign-extended)
max_sse2:
    movdqu xmm0, [rdi]                  ; the first 4 are the best so far
    mov ecx, 4
.vector:
    lea rax, [rcx + 4]
    cmp rax, rsi
    ja .horizontal
    movdqu xmm1, [rdi + rcx*4]
    call .max                           ; xmm0 = max(xmm0, xmm1) per lane
    add rcx, 4
    jmp .vector
.horizontal:                            ; the largest of the 4 lanes
    pshufd xmm1, xmm0, 0x4E
    call .max
    pshufd xmm1, xmm0, 0xB1
    call .max
    movd eax, xmm0
.tail:
    cmp rcx, rsi
    jae .done
    cmp eax, [rdi + rcx*4]
    jge .keep
    mov eax, [rdi + rcx*4]
.keep:
    inc rcx
    jmp .tail
.done:
    movsxd rax, eax
    ret
; xmm0 = max(xmm0, xmm1) for each signed dword, with SSE2 only
.max:
    movdqa xmm2, xmm1
    pcmpgtd xmm2, xmm0                  ; -1 where the new value is greater
    pand xmm1, xmm2                     ; new values where greater
    pandn xmm2, xmm0                    ; old values elsewhere (~mask & old)
    por xmm2, xmm1
    movdqa xmm0, xmm2
    ret

; max_sse41: the same with pmaxsd (SSE4.1)
max_sse41:
    movdqu xmm0, [rdi]
    mov ecx, 4
.vector:
    lea rax, [rcx + 4]
    cmp rax, rsi
    ja .horizontal
    movdqu xmm1, [rdi + rcx*4]
    pmaxsd xmm0, xmm1
    add rcx, 4
    jmp .vector
.horizontal:
    pshufd xmm1, xmm0, 0x4E
    pmaxsd xmm0, xmm1
    pshufd xmm1, xmm0, 0xB1
    pmaxsd xmm0, xmm1
    movd eax, xmm0
.tail:
    cmp rcx, rsi
    jae .done
    cmp eax, [rdi + rcx*4]
    jge .keep
    mov eax, [rdi + rcx*4]
.keep:
    inc rcx
    jmp .tail
.done:
    movsxd rax, eax
    ret

_start:
    lea rdi, [numbers]
    mov esi, COUNT
    call max_sse2
    mov rbx, rax
    print "SSE2:      largest is %d\n", rbx

    cpu_has CPU_SSE41
    .if rax == 1
        lea rdi, [numbers]
        mov esi, COUNT
        call max_sse41
    .else
        mov rax, rbx                    ; nothing to compare on this CPU
    .endif
    .if rax == rbx
        print "pmaxsd agrees (or SSE4.1 is missing)\n"
    .endif

    mov eax, [numbers]                  ; a plain loop
    mov ecx, 1
.plain:
    cmp eax, [numbers + rcx*4]
    jge .no
    mov eax, [numbers + rcx*4]
.no:
    inc ecx
    cmp ecx, COUNT
    jb .plain
    movsxd rax, eax
    print "plain loop: largest is %d\n", rax
    sys_exit 0
```

```text
SSE2:      largest is 1500
pmaxsd agrees (or SSE4.1 is missing)
plain loop: largest is 1500
```

The select: `pcmpgtd` makes a mask of the lanes where the new value is greater; `pand` keeps the new values there, `pandn` (which computes `~mask & other`) the old values elsewhere, `por` joins them. SSE4.1's `pmaxsd` does all four in one instruction. The horizontal part is the same as the sum in section 3 with "max" instead of "add". Starting from the first four elements (instead of the smallest int32) means the array must have at least 4 elements.

### 3. Sum of floats

```nasm
; sol3_fsum.asm - lesson 14, exercise 3: the sum of an array of floats
; values[i] = (i + 1) / 1000 for i = 0..1002, so the exact sum is 503.506.
; Floats have about 7 significant digits; the order of the additions
; changes the rounding, so the scalar and the 4-lane sums differ a little.
%include "fmt.inc"

COUNT equ 1003

section .data
thousand: dd 1000.0

section .bss
values: resd COUNT

section .text
global _start

; print_float LABEL, xmm - show a float with 6 decimals
%macro print_float 2
    cvtss2sd xmm0, %2                   ; widen to a double for print
    movq rax, xmm0
    print "%-24s %.6f\n", %1, rax
%endmacro

_start:
    xor ecx, ecx
.fill:
    lea eax, [ecx + 1]
    cvtsi2ss xmm0, eax
    divss xmm0, [thousand]
    movss [values + rcx*4], xmm0
    inc ecx
    cmp ecx, COUNT
    jb .fill

    ; scalar: one float at a time, in order
    xorps xmm6, xmm6
    xor ecx, ecx
.scalar:
    addss xmm6, [values + rcx*4]
    inc ecx
    cmp ecx, COUNT
    jb .scalar
    print_float "scalar float sum:", xmm6

    ; packed: four running sums, then a horizontal sum, then the tail
    xorps xmm0, xmm0
    xor ecx, ecx
.vector:
    lea eax, [ecx + 4]
    cmp eax, COUNT
    ja .horizontal
    movups xmm1, [values + rcx*4]
    addps xmm0, xmm1
    add ecx, 4
    jmp .vector
.horizontal:
    movhlps xmm1, xmm0                  ; {s2, s3} into the low half
    addps xmm0, xmm1                    ; {s0+s2, s1+s3, ...}
    movaps xmm1, xmm0
    shufps xmm1, xmm1, 0x55             ; s1+s3 into lane 0
    addss xmm0, xmm1
.tail:
    cmp ecx, COUNT
    jae .done
    addss xmm0, [values + rcx*4]
    inc ecx
    jmp .tail
.done:
    movaps xmm7, xmm0
    print_float "4-lane float sum:", xmm7

    ; the same floats added up as doubles: much closer to exact
    xorpd xmm5, xmm5
    xor ecx, ecx
.double:
    cvtss2sd xmm0, [values + rcx*4]
    addsd xmm5, xmm0
    inc ecx
    cmp ecx, COUNT
    jb .double
    movq rax, xmm5
    print "%-24s %.6f\n", "double sum:", rax
    sys_exit 0
```

```text
scalar float sum:        503.505981
4-lane float sum:        503.506012
double sum:              503.506000
```

A float has 24 bits of mantissa, about 7 decimal digits. Each addition rounds the result to that, and the error of each rounding depends on the size of the running total. The scalar loop adds 1003 numbers to one growing total; the packed loop adds them to four totals that are each about a quarter as large, then adds those. Different order, different roundings: both are "correct", neither is exact (503.506). Adding the same floats as doubles gives 503.506000. If you need the same result as a scalar loop, bit for bit, you cannot reorder the additions; if you need accuracy, add in doubles (`cvtps2pd` converts two floats at a time).

### 4. A SIMD memchr

```nasm
; sol4_memchr.asm - lesson 14, exercise 4: find a byte in a block of memory
; memchr16(buf, c, n) looks at 16 bytes per step and never reads a byte
; outside buf[0 .. n-1]: the last 1-15 bytes are done one at a time.
; The test puts every block right before a page that may not be read
; (mprotect PROT_NONE): one byte too far and the program crashes.
%include "fmt.inc"

PAGE equ 4096

section .bss
area:   resq 1                          ; two pages; the second is forbidden
checks: resq 1

section .text
global _start

; memchr16(rdi = buf, esi = byte, rdx = n) -> rax = address of the first
; byte equal to c, or 0
memchr16:
    movzx esi, sil
    imul esi, esi, 0x01010101
    movd xmm1, esi
    pshufd xmm1, xmm1, 0                ; c in all 16 lanes
    mov rax, rdi
    lea r8, [rdi + rdx]                 ; end (one past the last byte)
.vector:
    lea rcx, [rax + 16]
    cmp rcx, r8
    ja .tail                            ; fewer than 16 bytes left
    movdqu xmm0, [rax]
    pcmpeqb xmm0, xmm1
    pmovmskb ecx, xmm0
    test ecx, ecx
    jnz .found
    add rax, 16
    jmp .vector
.found:
    bsf ecx, ecx                        ; the first match in these 16
    add rax, rcx
    ret
.tail:
    cmp rax, r8
    jae .none
    cmp [rax], sil                      ; sil = c (low byte of the pattern)
    je .done
    inc rax
    jmp .tail
.none:
    xor eax, eax
.done:
    ret

; memchr_plain: the obvious loop, to check against
memchr_plain:
    mov rax, rdi
    lea r8, [rdi + rdx]
.loop:
    cmp rax, r8
    jae .none
    cmp [rax], sil
    je .done
    inc rax
    jmp .loop
.none:
    xor eax, eax
.done:
    ret

_start:
    sys_mmap 0, 2*PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0
    mov [area], rax
    lea rdi, [rax + PAGE]
    sys_mprotect rdi, PAGE, PROT_NONE   ; reading here = SIGSEGV
    ; fill the first page with 'a' .. 'z' repeated
    mov rdi, [area]
    xor ecx, ecx
.fill:
    mov eax, ecx
    xor edx, edx
    mov r8d, 26
    div r8d
    add dl, 'a'
    mov [rdi + rcx], dl
    inc ecx
    cmp ecx, PAGE
    jb .fill

    ; every length 0..100, every searched letter, block ending at the page end
    xor r12d, r12d                      ; n
.len:
    mov r13d, 'a' - 1                   ; one letter that never occurs: '`'
.letter:
    mov rbx, [area]
    add rbx, PAGE
    sub rbx, r12                        ; buf = page end - n
    mov rdi, rbx
    mov esi, r13d
    mov rdx, r12
    call memchr16
    mov r14, rax
    mov rdi, rbx
    mov esi, r13d
    mov rdx, r12
    call memchr_plain
    cmp rax, r14
    jne .wrong
    inc qword [checks]
    inc r13d
    cmp r13d, 'z'
    jbe .letter
    inc r12
    cmp r12, 100
    jbe .len
    print "%d searches agree with the plain loop; none read past the end\n", qword [checks]
    sys_exit 0
.wrong:
    print "length %d, letter %c: memchr16 %p, plain %p\n", r12, r13, r14, rax
    sys_exit 1
```

```text
2727 searches agree with the plain loop; none read past the end
```

The vector loop runs only while 16 bytes are left (`buf + 16 <= end`), so it never reads past `buf + n`; the last 0–15 bytes are checked one by one. Change `lea rcx, [rax + 16]` to `lea rcx, [rax + 1]` and the program dies with `SIGSEGV` on the first short block: the guard page is doing its job. Unlike `strlen`, this routine does not need aligned loads, because it knows where the data ends.

## Going further

- **The instructions:** [[SSE and SSE2 Overview]], [[SSE Integer Instructions]], [[Packed Floating-Point Arithmetic]], [[AVX and AVX2]], [[AVX-512 Overview]]; the notes for [[PCMPEQB]], [[PMOVMSKB]], [[PADDD]], [[PSHUFD]], [[PSHUFB]], [[PSADBW]], [[PMAXSD]], [[VPBROADCASTB]], [[VZEROUPPER]].
- **Detecting features:** [[CPU Feature Detection]], [[simd.inc]].
- **Speed:** [[Instruction Performance Basics]]. Measure with the real data size: a loop over 64 KiB runs from the cache, one over 1 GiB waits for memory, and there SSE2 and AVX2 often end up equally fast.
- **The library:** [[strlen]], [[str_chr]] and [[mem_eq]] use the techniques of this lesson; their tests (`tests/checks/simd.sh`) compare them with Python on thousands of random cases and on strings that end right before an unmapped page. [[mem_chr]], [[mem_count]] and [[mem_find]] (`lib/memfind.asm`) add AVX2 with run-time dispatch; `tests/checks/memfind.sh` checks them against byte loops on buffers that end at a page that may not be read.
- **More than one core:** SIMD works on many bytes in one core; [[thread.inc]] spreads work over all of them ([[parallel_for]], [[thread_start]]).

Next: [[Lesson 15 - The Everyday Loop]]
