; messy.asm - every kind of line nkfmt lines up (tests/checks/nkfmt.sh)
%include "proc.inc"
%include "opts.inc"
%define WIDTH   80              ; preprocessor lines are left alone
%macro twice 1
  %1
      %1   ; a macro body is left alone
%endmacro
section   .data
msg:   db "hi; there", 10   ; a ; inside a string is not a comment
       db `tab\t; and a backtick`, 0
len equ $-msg
counter: dq 0
table:  dq 1, 2, \
           3, 4      ; a continued line is left alone
section .bss
buf: resb 64 ; a buffer
verbose: resq 1
quiet: resq 1
struc Pt
.x: resq 1
.y:resq 1   ; a field
endstruc
  section .text
global _start
opts_begin options, "messy [options]", "Lines up."
opts_operands 0, 0
  opt_flag 'v', "verbose", verbose, "say more"
    opt_count   'q', "quiet", quiet, "say less"
opts_end
; add2(a, b) -> rax
proc add2, a, b
uses rbx
mov rax,[a]
      .if rax  ==  0   ; zero?
   mov rax,   1
  .else
add rax, [b]
    %rep 2
    nop
    %endrep
      .endif
.done:  ; out
endproc
_start:
mov rdi,msg ; a long comment that goes on
            ; and on
; nkfmt: off
  mov   rax ,  1        ; left as it is
; nkfmt: on
    print_lit "x", 10
        twice nop
    invoke add2, 1, 2
quit 0
