; libc.asm - lesson 11: calling the C library
; A program that defines main is linked with libc (nkbuild sees it) and can
; call any C function with ccall: arguments in rdi, rsi, rdx, rcx, r8, r9.

%include "proc.inc"
%include "fmt.inc"

extern printf, puts, toupper, atoi, fflush
; (not strlen: nasmkit has a macro of that name, which would take over the
;  name in this file; to call C's strlen, leave io.inc/fmt.inc out)

section .text
global main

proc main
    uses rbx
    invoke puts, "puts adds a newline by itself"
    invoke toupper, 'q'                 ; int toupper(int): rax = 'Q'
    ; C does not turn \n into a newline at run time - the C compiler does
    ; that. In NASM only `backquoted` strings know \n, so use them for C:
    invoke printf, `toupper of q is %c\n`, rax
    invoke atoi, "  -1234xyz"           ; C's own number parsing
    mov rbx, rax
    invoke printf, `atoi of '  -1234xyz' is %d\n`, rbx
    ; printf collects output in a buffer; print (nasmkit) writes at once.
    ; Mixing them, flush C's buffer first or the order gets mixed up when
    ; the output goes to a pipe or a file:
    invoke fflush, 0
    print "nasmkit's print, after fflush\n"
    return 0                            ; returning from main flushes too
endproc
