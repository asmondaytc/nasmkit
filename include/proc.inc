; =============================================================================
;  proc.inc - functions with named arguments and locals, and structured
;             control flow (.if/.while/.repeat)                     (nasmkit)
; =============================================================================
;
;  FUNCTIONS
;    proc NAME [, arg1 ... arg6]   start a function; args arrive in rdi, rsi,
;                                  rdx, rcx, r8, r9 (System V) and are stored
;                                  in the frame, so [arg1] is the first one
;    uses REG [, REG ...]          save callee-saved registers you change
;                                  (rbx, r12-r15); restored at return
;    local NAME [, NAME:BYTES ...] stack variables: NAME is 8 bytes,
;                                  NAME:64 is a 64-byte buffer (BYTES may
;                                  be a struc size: st:Stat_size)
;    return [VALUE]                leave the function (rax = VALUE if given)
;    endproc                       end of the function
;    invoke FUNC [, args...]       call a proc (or any C-ABI function)
;
;    proc sum3, a, b, c
;        mov rax, [a]
;        add rax, [b]
;        add rax, [c]
;    endproc                       ; rax = a + b + c
;    ...
;    invoke sum3, 1, 2, 3
;
;    Argument and local names are text macros for rbp-relative addresses
;    ("a" means rbp-8), valid from proc to endproc: write [a], qword [a],
;    lea rdi, [buf]. Procs follow the C calling convention, so C can call
;    them (callbacks) and they can be called with ccall.
;
;  CONTROL FLOW
;    .if COND / .elseif COND / .else / .endif
;    .while COND / .endw
;    .repeat / .until COND
;    .break [COND]  .continue [COND]       (innermost .while/.repeat)
;
;    COND is  LEFT OP RIGHT  with spaces around OP:
;        ==  !=                     equal / not equal
;        <  <=  >  >=               SIGNED compare
;        u<  u<=  u>  u>=           UNSIGNED compare (addresses, sizes, bytes)
;        f<  f<=  f>  f>=  f==  f!= DOUBLE compare (ucomisd): left an xmm
;                                   register, right xmm or qword [mem];
;                                   with a NaN all are false except f!=
;    LEFT is a register or a sized memory operand (qword [x], byte [rsi]);
;    RIGHT a register, immediate, or sized memory if LEFT is a register.
;    Or a flag test: zero carry sign overflow parity, or !zero etc.
;    Or a single operand: true if it is non-zero  (.if rax / .while byte [rsi])
;    Or a constant: .while 1 ... .endw loops until .break (no test emitted)
;    Several comparisons can be joined with && or with || (not both).
;
;  Every condition becomes cmp/test + one conditional jump: nothing hidden.
; =============================================================================

%ifndef NASMKIT_PROC_INC
%define NASMKIT_PROC_INC

%include "ccall.inc"
%include "io.inc"                ; jerr, or_die, fail, quit, strlen ...

%assign __nk_in_proc   0
%assign __nk_proc_id   0
%assign __nk_loop_id   0
%assign __nk_ldepth    0

; ------------------------------------------------------------ string helpers
; __nk_strfind "haystack", "needle"  ->  __nk_pos = 1-based position or 0
%macro __nk_strfind 2.nolist
  %assign __nk_pos 0
  %strlen %%hl %1
  %strlen %%nl %2
  %if %%hl >= %%nl
    %assign %%i 1
    %rep %%hl - %%nl + 1
      %substr %%piece %1 %%i, %%nl
      %ifidn %%piece, %2
        %assign __nk_pos %%i
        %exitrep
      %endif
      %assign %%i %%i + 1
    %endrep
  %endif
%endmacro

; ---------------------------------------------------------- condition code
; __nk_find_op "cond"  ->  __nk_op (operator name, e.g. "u<="), __nk_pos,
;                          __nk_oplen; __nk_pos = 0 if there is no operator
%macro __nk_find_op 1.nolist
  %assign __nk_oplen 0
  %define __nk_op ""
  %assign %%best 0
  %rep 1
    __nk_strfind %1, " f<= "
    %if __nk_pos
      %define __nk_op "f<="
      %assign __nk_oplen 5
      %exitrep
    %endif
    __nk_strfind %1, " f>= "
    %if __nk_pos
      %define __nk_op "f>="
      %assign __nk_oplen 5
      %exitrep
    %endif
    __nk_strfind %1, " f== "
    %if __nk_pos
      %define __nk_op "f=="
      %assign __nk_oplen 5
      %exitrep
    %endif
    __nk_strfind %1, " f!= "
    %if __nk_pos
      %define __nk_op "f!="
      %assign __nk_oplen 5
      %exitrep
    %endif
    __nk_strfind %1, " f< "
    %if __nk_pos
      %define __nk_op "f<"
      %assign __nk_oplen 4
      %exitrep
    %endif
    __nk_strfind %1, " f> "
    %if __nk_pos
      %define __nk_op "f>"
      %assign __nk_oplen 4
      %exitrep
    %endif
    __nk_strfind %1, " u<= "
    %if __nk_pos
      %define __nk_op "u<="
      %assign __nk_oplen 5
      %exitrep
    %endif
    __nk_strfind %1, " u>= "
    %if __nk_pos
      %define __nk_op "u>="
      %assign __nk_oplen 5
      %exitrep
    %endif
    __nk_strfind %1, " u< "
    %if __nk_pos
      %define __nk_op "u<"
      %assign __nk_oplen 4
      %exitrep
    %endif
    __nk_strfind %1, " u> "
    %if __nk_pos
      %define __nk_op "u>"
      %assign __nk_oplen 4
      %exitrep
    %endif
    __nk_strfind %1, " == "
    %if __nk_pos
      %define __nk_op "=="
      %assign __nk_oplen 4
      %exitrep
    %endif
    __nk_strfind %1, " != "
    %if __nk_pos
      %define __nk_op "!="
      %assign __nk_oplen 4
      %exitrep
    %endif
    __nk_strfind %1, " <= "
    %if __nk_pos
      %define __nk_op "<="
      %assign __nk_oplen 4
      %exitrep
    %endif
    __nk_strfind %1, " >= "
    %if __nk_pos
      %define __nk_op ">="
      %assign __nk_oplen 4
      %exitrep
    %endif
    __nk_strfind %1, " < "
    %if __nk_pos
      %define __nk_op "<"
      %assign __nk_oplen 3
      %exitrep
    %endif
    __nk_strfind %1, " > "
    %if __nk_pos
      %define __nk_op ">"
      %assign __nk_oplen 3
      %exitrep
    %endif
  %endrep
%endmacro

; __nk_cc_for "op", negate(0/1), swapped(0/1)  ->  %define __nk_cc  (e, ne, l, ...)
%macro __nk_cc_for 3.nolist
  %define %%op %1
  %if %3                                ; operands swapped: mirror the operator
    %ifidn %%op, "<"
      %define %%op ">"
    %elifidn %%op, ">"
      %define %%op "<"
    %elifidn %%op, "<="
      %define %%op ">="
    %elifidn %%op, ">="
      %define %%op "<="
    %elifidn %%op, "u<"
      %define %%op "u>"
    %elifidn %%op, "u>"
      %define %%op "u<"
    %elifidn %%op, "u<="
      %define %%op "u>="
    %elifidn %%op, "u>="
      %define %%op "u<="
    %endif
  %endif
  %ifidn %%op, "=="
    %define %%t e
    %define %%f ne
  %elifidn %%op, "!="
    %define %%t ne
    %define %%f e
  %elifidn %%op, "<"
    %define %%t l
    %define %%f ge
  %elifidn %%op, "<="
    %define %%t le
    %define %%f g
  %elifidn %%op, ">"
    %define %%t g
    %define %%f le
  %elifidn %%op, ">="
    %define %%t ge
    %define %%f l
  %elifidn %%op, "u<"
    %define %%t b
    %define %%f ae
  %elifidn %%op, "u<="
    %define %%t be
    %define %%f a
  %elifidn %%op, "u>"
    %define %%t a
    %define %%f be
  %elifidn %%op, "u>="
    %define %%t ae
    %define %%f b
  %endif
  %if %2
    %xdefine __nk_cc %%f
  %else
    %xdefine __nk_cc %%t
  %endif
%endmacro

; __nk_flagcc "word"  ->  __nk_flag = 1, __nk_cct / __nk_ccf = condition codes
; for "true" / "false" if the condition is a flag name (zero, !zero, carry...)
%macro __nk_flagcc 1.nolist
  %assign __nk_flag 1
  %ifidni %1, "zero"
    %define __nk_cct z
    %define __nk_ccf nz
  %elifidni %1, "!zero"
    %define __nk_cct nz
    %define __nk_ccf z
  %elifidni %1, "carry"
    %define __nk_cct c
    %define __nk_ccf nc
  %elifidni %1, "!carry"
    %define __nk_cct nc
    %define __nk_ccf c
  %elifidni %1, "sign"
    %define __nk_cct s
    %define __nk_ccf ns
  %elifidni %1, "!sign"
    %define __nk_cct ns
    %define __nk_ccf s
  %elifidni %1, "overflow"
    %define __nk_cct o
    %define __nk_ccf no
  %elifidni %1, "!overflow"
    %define __nk_cct no
    %define __nk_ccf o
  %elifidni %1, "parity"
    %define __nk_cct p
    %define __nk_ccf np
  %elifidni %1, "!parity"
    %define __nk_cct np
    %define __nk_ccf p
  %else
    %assign __nk_flag 0
  %endif
%endmacro

; __nk_is_reg TOKENS  ->  __nk_found = 1 if a general-purpose register
%macro __nk_is_reg 1.nolist
  %assign __nk_found 0
  %ifid %1
    __nk_inlist %1, rax,rbx,rcx,rdx,rsi,rdi,rbp,rsp,r8,r9,r10,r11,r12,r13,r14,r15, \
      eax,ebx,ecx,edx,esi,edi,ebp,esp,r8d,r9d,r10d,r11d,r12d,r13d,r14d,r15d, \
      ax,bx,cx,dx,si,di,bp,sp,r8w,r9w,r10w,r11w,r12w,r13w,r14w,r15w, \
      al,bl,cl,dl,sil,dil,bpl,spl,r8b,r9b,r10b,r11b,r12b,r13b,r14b,r15b,ah,bh,ch,dh
    %if __nk_found == 0                 ; segment and x87 registers
      __nk_inlist %1, cs,ds,es,fs,gs,ss,st0,st1,st2,st3,st4,st5,st6,st7
    %endif
  %endif
%endmacro

; __nk_is_insn NAME - __nk_found = 1 if NAME is an instruction that macros
; such as .if, .while, print or invoke write into the code: an argument or
; local with that name would replace the instruction itself
%macro __nk_is_insn 1.nolist
  %assign __nk_found 0
  %ifid %1
    __nk_inlist %1, cmp,test,mov,lea,jmp,call,ret,push,pop,add,sub,and,or,xor, \
      inc,dec,neg,not,shl,shr,sar,imul,mul,div,idiv,movsx,movsxd,movzx, \
      leave,syscall,nop,ucomisd,comisd,movq,movsd,cqo,bt,bts,btr
  %endif
%endmacro

%macro __nk_is_sizeword 1.nolist
  %assign __nk_found 0
  %ifid %1
    __nk_inlist %1, byte,word,dword,qword,tword,oword,yword,zword
  %endif
%endmacro

; __nk_one_cond WANT(0 = jump when false, 1 = jump when true), LABEL, "cond"
%macro __nk_one_cond 3.nolist
  %define %%s %3
  __nk_find_op %%s
  %if __nk_pos == 0
    ; no comparison operator: a flag name, or "operand is non-zero"
    %deftok %%tok %%s
    %defstr %%trim %%tok
    __nk_flagcc %%trim
    %if __nk_flag
      %if %1
        j%[__nk_cct] %2
      %else
        j%[__nk_ccf] %2
      %endif
    %else
      ; "=" is not an operator here: the comparison is "=="
      __nk_strfind %%trim, "="
      %if __nk_pos
        %strcat %%m "condition ", %%trim, ": use == to compare (= alone is not a comparison)"
        %fatal %%m
      %endif
      ; an operator without spaces around it is a mistake, not an operand
      %assign %%bad 0
      %rep 1
        __nk_strfind %%trim, "<"
        %if __nk_pos
          %assign %%bad 1
          %exitrep
        %endif
        __nk_strfind %%trim, ">"
        %if __nk_pos
          %assign %%bad 1
          %exitrep
        %endif
        __nk_strfind %%trim, "=="
        %if __nk_pos
          %assign %%bad 1
          %exitrep
        %endif
        __nk_strfind %%trim, "!="
        %if __nk_pos
          %assign %%bad 1
        %endif
      %endrep
      %if %%bad
        %strcat %%m "condition ", %%trim, ": put spaces around the operator (rax > 10, not rax>10)"
        %fatal %%m
      %endif
      %ifnum %%tok
        ; a constant: .while 1 loops until .break; .if 0 skips its block
        %if %1 && (%%tok) != 0
          jmp %2
        %elif %1 == 0 && (%%tok) == 0
          jmp %2
        %endif
        %exitmacro
      %endif
      __nk_is_reg %%tok
      %if __nk_found
        test %%tok, %%tok
      %else
        __nk_check_sized %%trim
        cmp %%tok, 0
      %endif
      %if %1
        jnz %2
      %else
        jz %2
      %endif
    %endif
  %else
    %strlen %%len %%s
    %substr %%lhs %%s 1, __nk_pos - 1
    %substr %%rhs %%s __nk_pos + __nk_oplen, %%len - (__nk_pos + __nk_oplen) + 1
    %deftok %%l %%lhs
    %deftok %%r %%rhs
    %substr %%f __nk_op 1, 1
    %ifidn %%f, "f"
      __nk_fcmp %1, %2, %%l, %%r
      %exitmacro
    %endif
    %assign %%swap 0
    %ifnum %%l
      %assign %%swap 1                  ; "5 < rax": compare rax, 5 instead
    %endif
    %if %%swap
      __nk_check_sized %%rhs
      cmp %%r, %%l
    %else
      __nk_is_reg %%l
      %if __nk_found == 0
        __nk_check_sized %%lhs
      %endif
      cmp %%l, %%r
    %endif
    __nk_cc_for __nk_op, 1 - %1, %%swap
    j%[__nk_cc] %2
  %endif
%endmacro

; __nk_fcmp WANT, LABEL, LEFT, RIGHT  (operator in __nk_op: f< f<= f> f>= f== f!=)
;   ucomisd LEFT, RIGHT, then jumps that treat NaN ("unordered", PF = 1) as
;   C does: every comparison with a NaN is false, except f!= which is true.
%macro __nk_fcmp 4.nolist
  %assign %%x 0
  %rep 16
    %ifidni %3, xmm%[%%x]
      %assign %%x 100
      %exitrep
    %endif
    %assign %%x %%x + 1
  %endrep
  %if %%x != 100
    %defstr %%t %3
    %strcat %%m "float condition: the left side must be an xmm register, not ", %%t
    %fatal %%m
  %endif
  ucomisd %3, %4
  %define %%op __nk_op
  %ifidn %%op, "f>"
    %if %1
      ja %2
    %else
      jbe %2
    %endif
  %elifidn %%op, "f>="
    %if %1
      jae %2
    %else
      jb %2
    %endif
  %elifidn %%op, "f<"
    %if %1
      jp %%skip
      jb %2
    %else
      jp %2
      jae %2
    %endif
  %elifidn %%op, "f<="
    %if %1
      jp %%skip
      jbe %2
    %else
      jp %2
      ja %2
    %endif
  %elifidn %%op, "f=="
    %if %1
      jp %%skip
      je %2
    %else
      jp %2
      jne %2
    %endif
  %elifidn %%op, "f!="
    %if %1
      jp %2
      jne %2
    %else
      jp %%skip
      je %2
    %endif
  %endif
%%skip:
%endmacro

; memory on the left of a comparison must say its size
%macro __nk_check_sized 1.nolist
  %substr %%first %1 1, 1
  %ifidn %%first, "["
    %strcat %%m "condition operand ", %1, " needs a size: write byte/word/dword/qword [...]"
    %fatal %%m
  %endif
%endmacro

; __nk_cond WANT, LABEL, COND...   (handles && and ||)
%macro __nk_cond 3+.nolist
  %defstr %%s %3
  __nk_strfind %%s, " && "
  %assign %%and __nk_pos
  __nk_strfind %%s, " || "
  %assign %%or __nk_pos
  %if %%and && %%or
    %fatal "a condition cannot mix && and ||: use nested .if or .elseif"
  %elif %%and || %%or
    %if %%and
      %define %%sep " && "
    %else
      %define %%sep " || "
    %endif
    %define %%rest %%s
    %rep 32
      __nk_strfind %%rest, %%sep
      %if __nk_pos == 0
        %exitrep
      %endif
      %strlen %%len %%rest
      %substr %%part %%rest 1, __nk_pos - 1
      %substr %%rest %%rest __nk_pos + 4, %%len - __nk_pos - 3
      ; a part that is not the last one
      %if %%and
        %if %1
          __nk_one_cond 0, %%skip, %%part      ; any false: whole && is false
        %else
          __nk_one_cond 0, %2, %%part
        %endif
      %else
        %if %1
          __nk_one_cond 1, %2, %%part          ; any true: whole || is true
        %else
          __nk_one_cond 1, %%skip, %%part
        %endif
      %endif
    %endrep
    __nk_one_cond %1, %2, %%rest               ; the last part decides
%%skip:
  %else
    __nk_one_cond %1, %2, %%s
  %endif
%endmacro

; -------------------------------------------------------------- .if family
%macro .if 1+.nolist
  %push nkif
  %assign %$n 0
  __nk_cond 0, %$next0, %1
%endmacro

%macro .elseif 1+.nolist
  %ifnctx nkif
    %fatal ".elseif without a matching .if"
  %elifdef %$else_seen
    %fatal ".elseif after .else: it could never run"
  %else
    jmp %$end
  %$next%[%$n]:
    %assign %$n %$n + 1
    __nk_cond 0, %$next%[%$n], %1
  %endif
%endmacro

%macro .else 0.nolist
  %ifnctx nkif
    %fatal ".else without a matching .if"
  %elifdef %$else_seen
    %fatal "two .else in one .if"
  %else
    %define %$else_seen
    jmp %$end
  %$next%[%$n]:
    %assign %$n %$n + 1
  %endif
%endmacro

%macro .endif 0.nolist
  %ifnctx nkif
    %fatal ".endif without a matching .if"
  %else
  %$next%[%$n]:
  %$end:
    %pop
  %endif
%endmacro

; ------------------------------------------------------------------- loops
; Loops get global numbers so .break/.continue find the innermost loop even
; from inside nested .if blocks.
%macro __nk_loop_push 0.nolist
  %assign __nk_loop_id __nk_loop_id + 1
  %assign __nk_ldepth __nk_ldepth + 1
  %xdefine __nk_lstack%[__nk_ldepth] __nk_loop_id
%endmacro
%macro __nk_loop_pop 0.nolist
  %undef __nk_lstack%[__nk_ldepth]
  %assign __nk_ldepth __nk_ldepth - 1
%endmacro

%macro .while 1+.nolist
  __nk_loop_push
  %push nkwhile
  %xdefine %$id __nk_loop_id
..@nkloop%[%$id]_cont:
  __nk_cond 0, ..@nkloop%[%$id]_end, %1
%endmacro

%macro .endw 0.nolist
  %ifnctx nkwhile
    %fatal ".endw without a matching .while (or an unclosed .if inside it)"
  %else
    jmp ..@nkloop%[%$id]_cont
..@nkloop%[%$id]_end:
    %pop
    __nk_loop_pop
  %endif
%endmacro

%macro .repeat 0.nolist
  __nk_loop_push
  %push nkrepeat
  %xdefine %$id __nk_loop_id
..@nkloop%[%$id]_top:
%endmacro

%macro .until 1+.nolist
  %ifnctx nkrepeat
    %fatal ".until without a matching .repeat (or an unclosed .if inside it)"
  %else
..@nkloop%[%$id]_cont:
    __nk_cond 0, ..@nkloop%[%$id]_top, %1
..@nkloop%[%$id]_end:
    %pop
    __nk_loop_pop
  %endif
%endmacro

%macro .break 0-1+.nolist
  %if __nk_ldepth == 0
    %fatal ".break outside a .while/.repeat loop"
  %else
    %xdefine %%id __nk_lstack%[__nk_ldepth]
    %if %0
      __nk_cond 1, ..@nkloop%[%%id]_end, %1
    %else
      jmp ..@nkloop%[%%id]_end
    %endif
  %endif
%endmacro

%macro .continue 0-1+.nolist
  %if __nk_ldepth == 0
    %fatal ".continue outside a .while/.repeat loop"
  %else
    %xdefine %%id __nk_lstack%[__nk_ldepth]
    %if %0
      __nk_cond 1, ..@nkloop%[%%id]_cont, %1
    %else
      jmp ..@nkloop%[%%id]_cont
    %endif
  %endif
%endmacro

; ------------------------------------------------------------- procedures
; Argument and local names are single-line macros (count -> rbp - 16) that
; must disappear at endproc. NASM cannot %undef a name it only has as a
; string without expanding it first, so:
;   * names of 2+ characters are rebuilt from two pieces ("c" + "ount"):
;     a pasted token is not expanded again;
;   * 1-character names are undefined from a fixed table.
%macro __nk_undef1 1.nolist             ; "x" -> %undef x
  %ifidn %1, "a"
    %undef a
  %elifidn %1, "b"
    %undef b
  %elifidn %1, "c"
    %undef c
  %elifidn %1, "d"
    %undef d
  %elifidn %1, "e"
    %undef e
  %elifidn %1, "f"
    %undef f
  %elifidn %1, "g"
    %undef g
  %elifidn %1, "h"
    %undef h
  %elifidn %1, "i"
    %undef i
  %elifidn %1, "j"
    %undef j
  %elifidn %1, "k"
    %undef k
  %elifidn %1, "l"
    %undef l
  %elifidn %1, "m"
    %undef m
  %elifidn %1, "n"
    %undef n
  %elifidn %1, "o"
    %undef o
  %elifidn %1, "p"
    %undef p
  %elifidn %1, "q"
    %undef q
  %elifidn %1, "r"
    %undef r
  %elifidn %1, "s"
    %undef s
  %elifidn %1, "t"
    %undef t
  %elifidn %1, "u"
    %undef u
  %elifidn %1, "v"
    %undef v
  %elifidn %1, "w"
    %undef w
  %elifidn %1, "x"
    %undef x
  %elifidn %1, "y"
    %undef y
  %elifidn %1, "z"
    %undef z
  %elifidn %1, "A"
    %undef A
  %elifidn %1, "B"
    %undef B
  %elifidn %1, "C"
    %undef C
  %elifidn %1, "D"
    %undef D
  %elifidn %1, "E"
    %undef E
  %elifidn %1, "F"
    %undef F
  %elifidn %1, "G"
    %undef G
  %elifidn %1, "H"
    %undef H
  %elifidn %1, "I"
    %undef I
  %elifidn %1, "J"
    %undef J
  %elifidn %1, "K"
    %undef K
  %elifidn %1, "L"
    %undef L
  %elifidn %1, "M"
    %undef M
  %elifidn %1, "N"
    %undef N
  %elifidn %1, "O"
    %undef O
  %elifidn %1, "P"
    %undef P
  %elifidn %1, "Q"
    %undef Q
  %elifidn %1, "R"
    %undef R
  %elifidn %1, "S"
    %undef S
  %elifidn %1, "T"
    %undef T
  %elifidn %1, "U"
    %undef U
  %elifidn %1, "V"
    %undef V
  %elifidn %1, "W"
    %undef W
  %elifidn %1, "X"
    %undef X
  %elifidn %1, "Y"
    %undef Y
  %elifidn %1, "Z"
    %undef Z
  %elifidn %1, "_"
    %undef _
  %endif
%endmacro

%macro __nk_undef_name 1.nolist         ; "name"
  %strlen %%n %1
  %if %%n == 1
    __nk_undef1 %1
  %else
    ; rebuild the name from two pieces neither of which is itself a macro
    ; (a piece that is would expand): try every place to split it
    %assign %%done 0
    %assign %%i 1
    %rep %%n - 1
      %substr %%a %1 1, %%i
      %substr %%b %1 %%i + 1, %%n - %%i
      %deftok %%ta %%a
      %deftok %%tb %%b
      %defstr %%ea %[%%ta]
      %defstr %%eb %[%%tb]
      %ifidn %%ea, %%a
        %ifidn %%eb, %%b
          %undef %[%%ta]%[%%tb]
          %assign %%done 1
          %exitrep
        %endif
      %endif
      %assign %%i %%i + 1
    %endrep
    %if %%done == 0
      %strcat %%m "proc: cannot release the name ", %1, " at endproc: rename it"
      %fatal %%m
    %endif
  %endif
%endmacro

%macro __nk_undef_all 0-*.nolist        ; "a", "b", ...
  ; one-letter names first: they could otherwise be a piece of a longer one
  %rep %0
    %strlen %%n %1
    %if %%n == 1
      __nk_undef_name %1
    %endif
    %rotate 1
  %endrep
  %rep %0
    %strlen %%n %1
    %if %%n > 1
      __nk_undef_name %1
    %endif
    %rotate 1
  %endrep
%endmacro

; record a name (as a string) defined inside the proc, for endproc
%macro __nk_proc_name 1.nolist
  %ifidn __nk_proc_names, ""
    %xdefine __nk_proc_names %1
  %else
    %xdefine __nk_proc_names __nk_proc_names, %1
  %endif
%endmacro

; __nk_proc_define "name", OFFSET  ->  name means rbp - OFFSET
%macro __nk_proc_define 2.nolist
  %deftok %%t %1
  %xdefine %[%%t] rbp - %2
  __nk_proc_name %1
%endmacro

%macro proc 1-7.nolist
  %if __nk_in_proc
    %fatal "proc inside a proc: close the previous one with endproc"
  %endif
  %assign __nk_in_proc 1
  %assign __nk_proc_id __nk_proc_id + 1
  %assign __nk_proc_off 0
  %assign __nk_proc_nsym 0              ; locals sized by assembler symbols
  %define __nk_proc_names ""
  %define __nk_proc_uses ""
  %define __nk_proc_nuses 0
  %assign __nk_proc_nuses 0
  %assign __nk_loop_base __nk_ldepth
%1:
  push rbp
  mov rbp, rsp
  sub rsp, ..@nkproc%[__nk_proc_id]_frame
  %assign %%i 0
  %rep %0 - 1
    %rotate 1
    %assign %%i %%i + 1
    %ifnid %1
      %fatal "proc argument names must be identifiers"
    %endif
    __nk_is_reg %1
    %if __nk_found
      %defstr %%r %1
      %strcat %%m "proc argument ", %%r, " is a register name: pick another name"
      %fatal %%m
    %endif
    __nk_is_insn %1
    %if __nk_found
      %defstr %%r %1
      %strcat %%m "proc argument ", %%r, " is an instruction name: pick another name (inside the proc it would replace the instruction)"
      %fatal %%m
    %endif
    __nk_is_sizeword %1
    %if __nk_found
      %defstr %%r %1
      %strcat %%m "proc argument ", %%r, " is an operand size word: pick another name (inside the proc it would break every '", %%r, " [...]')"
      %fatal %%m
    %endif
    %defstr %%nm %1
    %assign __nk_proc_off __nk_proc_off + 8
    __nk_proc_define %%nm, __nk_proc_off
    %if %%i == 1
      mov [rbp - __nk_proc_off], rdi
    %elif %%i == 2
      mov [rbp - __nk_proc_off], rsi
    %elif %%i == 3
      mov [rbp - __nk_proc_off], rdx
    %elif %%i == 4
      mov [rbp - __nk_proc_off], rcx
    %elif %%i == 5
      mov [rbp - __nk_proc_off], r8
    %else
      mov [rbp - __nk_proc_off], r9
    %endif
  %endrep
%endmacro

; __nk_has_symbol "text" -> __nk_found = 1 if the text names an assembler
; symbol (a name like Item_size, or $), 0 if it is only numbers and
; operators (0x10 and 10h are numbers: a letter after a digit is not a name)
%define __nk_idstart "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_.?@$"
%define __nk_idchar  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_.?@$#~0123456789"
%macro __nk_has_symbol 1.nolist
  %assign %%found 0
  %strlen %%n %1
  %assign %%i 1
  %define %%prev ""
  %rep %%n
    %substr %%c %1 %%i, 1
    __nk_strfind __nk_idstart, %%c
    %if __nk_pos
      %ifidn %%prev, ""
        %assign %%found 1
        %exitrep
      %endif
      __nk_strfind __nk_idchar, %%prev
      %if __nk_pos == 0
        %assign %%found 1
        %exitrep
      %endif
    %endif
    %xdefine %%prev %%c
    %assign %%i %%i + 1
  %endrep
  %assign __nk_found %%found
%endmacro

; local NAME [, NAME:BYTES ...]
; BYTES is a number or a constant expression. When it names an assembler
; symbol (local st:Stat_size, items:Item_size * 4: struc sizes are equ
; symbols, which the preprocessor cannot always evaluate, e.g. a struc
; defined further down), this local and every later one get their offsets
; as equ symbols (..@nkprocN_oK) that NASM resolves when it assembles; the
; layout rules are the same (rounded to 8, 16-byte aligned from 16 bytes).
%macro local 1-*.nolist
  %if __nk_in_proc == 0
    %fatal "local outside a proc"
  %endif
  %rep %0
    %defstr %%spec %1
    %assign %%symbolic 0
    __nk_strfind %%spec, ":"
    %if __nk_pos
      %strlen %%len %%spec
      %substr %%nm %%spec 1, __nk_pos - 1
      %substr %%sz %%spec __nk_pos + 1, %%len - __nk_pos
      %deftok %%size %%sz
      %ifnum %%size
      %else
        %defstr %%expanded %[%%size]
        __nk_has_symbol %%expanded
        %assign %%symbolic __nk_found
      %endif
      %if %%symbolic == 0
        %assign %%bytes ((%%size) + 7) & ~7
      %endif
    %else
      %define %%nm %%spec
      %assign %%bytes 8
    %endif
    %deftok %%ntok %%nm
    __nk_is_reg %%ntok
    %if __nk_found
      %strcat %%m "local ", %%nm, " is a register name: pick another name"
      %fatal %%m
    %endif
    __nk_is_insn %%ntok
    %if __nk_found
      %strcat %%m "local ", %%nm, " is an instruction name: pick another name (inside the proc it would replace the instruction)"
      %fatal %%m
    %endif
    __nk_is_sizeword %%ntok
    %if __nk_found
      %strcat %%m "local ", %%nm, " is an operand size word: pick another name (inside the proc it would break every '", %%nm, " [...]')"
      %fatal %%m
    %endif
    %if %%symbolic || __nk_proc_nsym
      ; offset = prev + bytes, rounded up to 16 if bytes >= 16, computed by
      ; the assembler: ..@nkprocN_oK equ ...
      %if __nk_proc_nsym
        %xdefine %%prev ..@nkproc%[__nk_proc_id]_o%[__nk_proc_nsym]
      %else
        %xdefine %%prev __nk_proc_off
      %endif
      %if %%symbolic
        %xdefine %%b (((%%size) + 7) & ~7)
      %else
        %xdefine %%b %%bytes
      %endif
      %assign __nk_proc_nsym __nk_proc_nsym + 1
..@nkproc%[__nk_proc_id]_o%[__nk_proc_nsym] equ (%%prev) + %%b + ((%%b >= 16) * ((16 - (((%%prev) + %%b) & 15)) & 15))
      __nk_proc_define %%nm, ..@nkproc%[__nk_proc_id]_o%[__nk_proc_nsym]
    %else
      %if %%bytes >= 16                 ; buffers: 16-byte aligned for SSE
        %assign __nk_proc_off ((__nk_proc_off + %%bytes + 15) & ~15)
      %else
        %assign __nk_proc_off __nk_proc_off + %%bytes
      %endif
      __nk_proc_define %%nm, __nk_proc_off
    %endif
    %rotate 1
  %endrep
%endmacro

; uses REG, ... - push now, pop (in reverse) at return
%macro uses 1-*.nolist
  %if __nk_in_proc == 0
    %fatal "uses outside a proc"
  %endif
  %rep %0
    __nk_check_arg %1
    push %1
    %assign __nk_proc_nuses __nk_proc_nuses + 1
    %xdefine __nk_proc_use%[__nk_proc_nuses] %1
    %rotate 1
  %endrep
%endmacro

%macro return 0-1.nolist
  %if __nk_in_proc == 0
    %fatal "return outside a proc"
  %endif
  %if %0
    %ifnidni %1, rax
      mov rax, %1
    %endif
  %endif
  jmp ..@nkproc%[__nk_proc_id]_exit
%endmacro

%macro endproc 0.nolist
  %if __nk_in_proc == 0
    %fatal "endproc without proc"
  %endif
  %ifctx nkif
    %fatal "unclosed .if before endproc"
  %elifctx nkwhile
    %fatal "unclosed .while before endproc"
  %elifctx nkrepeat
    %fatal "unclosed .repeat before endproc"
  %endif
..@nkproc%[__nk_proc_id]_exit:
  %rep __nk_proc_nuses
    pop __nk_proc_use%[__nk_proc_nuses]
    %undef __nk_proc_use%[__nk_proc_nuses]
    %assign __nk_proc_nuses __nk_proc_nuses - 1
  %endrep
  leave
  ret
  %if __nk_proc_nsym
..@nkproc%[__nk_proc_id]_frame equ (..@nkproc%[__nk_proc_id]_o%[__nk_proc_nsym] + 15) & ~15
  %else
..@nkproc%[__nk_proc_id]_frame equ (__nk_proc_off + 15) & ~15
  %endif
  %ifnidn __nk_proc_names, ""
    __nk_undef_all __nk_proc_names
  %endif
  %assign __nk_in_proc 0
%endmacro

; invoke FUNC [, args] - call a proc (or any C-ABI function)
%macro invoke 1-7.nolist
  ccall %{1:-1}
%endmacro

%endif ; NASMKIT_PROC_INC
