; sol3.asm - exercise 3: stats.asm with both nklint warnings fixed
%include "fmt.inc"

struc Stats
  .count: resd 1
  .max:   resd 1
endstruc

section .data
nums:   dd 12, 7, 31, 5, 19
N       equ ($ - nums) / 4

section .bss
st:     resb Stats_size

section .text
global _start

_start:
    mov dword [st + Stats.max], 0
    xor r12d, r12d                      ; fixed: the counter in r12, which print keeps
    .while r12 < N
        mov eax, [nums + r12*4]
        .if eax > dword [st + Stats.max]
            mov [st + Stats.max], eax
        .endif
        print "."                       ; one dot per number
        inc r12
    .endw
    mov [st + Stats.count], r12d        ; fixed: 4 bytes, the field's size
    mov eax, [st + Stats.count]
    mov ebx, [st + Stats.max]
    print "\n%d numbers, the largest is %d\n", rax, rbx
    sys_exit 0
