; first_try.asm - lesson 15: temperature readings like "98F", turned into
;   degrees Celsius. The first version, as it was typed: it has three bugs.
%include "fmt.inc"
%include "proc.inc"

struc Reading
  .value: resq 1                ; the number
  .unit:  resb 1                ; 'C' or 'F'
  .ok:    resb 1                ; 1 if the text was a reading
  .pad:   resb 6
endstruc

section .data
texts:  dq t1, t2, t3, t4, t5
COUNT   equ ($ - texts) / 8
t1:     db "23C", 0
t2:     db "98F", 0
t3:     db "7C", 0
t4:     db "hot", 0
t5:     db "451F", 0

section .bss
rec:    resb Reading_size

section .text
global _start

; parse_num(text) -> rax = the number the digits at text make,
;                    rdx = the address after the last digit
proc parse_num, text
    mov rsi, [text]
    xor eax, eax
    .while byte [rsi] >= '0' && byte [rsi] <= '9'
        movzx ecx, byte [rsi]
        sub ecx, '0'                    ; the digit's value
        add rax, rcx
        imul rax, rax, 10
        inc rsi
    .endw
    mov rdx, rsi
endproc

; parse_reading(text, r) - fill the Reading at r from a text like "98F"
proc parse_reading, text, r
    uses rbx
    mov rbx, [r]
    mov byte [rbx + Reading.ok], 0
    invoke parse_num, qword [text]
    .if rdx == qword [text]
        return                          ; no digits: not a reading
    .endif
    mov [rbx + Reading.value], rax
    movzx eax, byte [rdx]               ; the letter after the digits
    .if rax != 'C' && rax != 'F'
        return
    .endif
    mov byte [rbx + Reading.ok], 1
    mov [rbx + Reading.unit], rax
endproc

; show(text, r) - print the text and the reading in degrees Celsius
proc show, text, r
    uses rbx
    mov rbx, [r]
    .if byte [rbx + Reading.ok] == 0
        print "%-5s : not a reading\n", qword [text]
        return
    .endif
    mov rax, [rbx + Reading.value]
    .if byte [rbx + Reading.unit] == 'F'
        sub rax, 32                     ; C = (F - 32) * 5 / 9
        imul rax, rax, 5
        cqo
        mov rcx, 9
        idiv rcx
    .endif
    print "%-5s = ", qword [text]
    print "%d C\n", rax
endproc

_start:
    xor r12d, r12d
    .while r12 < COUNT
        mov r13, [texts + r12*8]
        invoke parse_reading, r13, rec
        invoke show, r13, rec
        inc r12
    .endw
    sys_exit 0
