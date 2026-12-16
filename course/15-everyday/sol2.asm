; sol2.asm - exercise 2: reading.asm, with readings below zero ("-5C")
%include "fmt.inc"
%include "proc.inc"

struc Reading
  .value: resq 1                ; the number
  .unit:  resb 1                ; 'C' or 'F'
  .ok:    resb 1                ; 1 if the text was a reading
  .pad:   resb 6
endstruc

section .data
texts:  dq t1, t2, t3, t4, t5, t6, t7
COUNT   equ ($ - texts) / 8
t1:     db "23C", 0
t2:     db "98F", 0
t3:     db "7C", 0
t4:     db "hot", 0
t5:     db "451F", 0
t6:     db "-5C", 0
t7:     db "-40F", 0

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
        imul rax, rax, 10               ; fixed: first make room ...
        add rax, rcx                    ; ... then add the digit
        inc rsi
    .endw
    mov rdx, rsi
endproc

; parse_reading(text, r) - fill the Reading at r from a text like "98F"
proc parse_reading, text, r
    uses rbx, r12, r13
    mov rbx, [r]
    mov byte [rbx + Reading.ok], 0
    mov r12, [text]                     ; where the digits start
    xor r13d, r13d                      ; 1 if there is a minus sign
    .if byte [r12] == '-'
        mov r13d, 1
        inc r12
    .endif
    invoke parse_num, r12
    .if rdx == r12
        return                          ; no digits: not a reading
    .endif
    .if r13 == 1
        neg rax
    .endif
    mov [rbx + Reading.value], rax
    movzx eax, byte [rdx]               ; the letter after the digits
    .if rax != 'C' && rax != 'F'
        return
    .endif
    mov byte [rbx + Reading.ok], 1
    mov [rbx + Reading.unit], al        ; fixed: one byte, the field's size
endproc

; to_celsius(value, unit) -> rax = value in degrees Celsius (unit 'C' or 'F')
proc to_celsius, value, unit
    mov rax, [value]
    .if qword [unit] == 'F'
        sub rax, 32                     ; C = (F - 32) * 5 / 9
        imul rax, rax, 5
        cqo
        mov rcx, 9
        idiv rcx
    .endif
endproc

; show(text, r) - print the text and the reading in degrees Celsius
proc show, text, r
    uses rbx, r12
    mov rbx, [r]
    .if byte [rbx + Reading.ok] == 0
        print "%-5s : not a reading\n", qword [text]
        return
    .endif
    movzx eax, byte [rbx + Reading.unit]
    invoke to_celsius, qword [rbx + Reading.value], rax
    mov r12, rax                        ; fixed: kept where print cannot reach
    print "%-5s = ", qword [text]
    print "%d C\n", r12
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
