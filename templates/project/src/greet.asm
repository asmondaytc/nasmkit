; greet.asm - helper functions for {{NAME}}

%include "proc.inc"
%include "fmt.inc"
%include "greet.inc"

section .text

proc greet, name
    print "Hello, %s!\n", qword [name]
endproc

proc count_chars, str, char
    uses rbx
    mov rbx, [str]
    xor eax, eax
    mov rdx, [char]
    .while byte [rbx] != 0
        .if byte [rbx] == dl
            inc rax
        .endif
        inc rbx
    .endw
endproc
