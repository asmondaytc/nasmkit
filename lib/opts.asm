; =============================================================================
;  lib/opts.asm - command-line options from a table, for opts.inc    (nasmkit)
; =============================================================================
;  long  nk_opts_parse(NkOpts *table)   rax = operand count, rdx = their
;                                       array, rcx = the table that read the
;                                       last arguments (a command's); exits
;                                       on -h, --version and on mistakes
;  char *nk_opts_operand(long i)        operand i, or 0
;  void  nk_opts_help(NkOpts *table)    the help text on stdout
;  nk_opts_fail_begin()                 "PROGRAM: " on stderr (keeps every
;                                       register: opts_fail's eprint follows)
;  nk_opts_fail_end()                   newline, usage line, exit
;  globals: nk_opts_count, nk_opts_list (the operands of the last parse)
;
;  System calls only. Not thread-safe: one table at a time, parsed at the
;  start of a program. Output goes through a small buffer of its own.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "proc.inc"
%include "opts.inc"

extern nk_argc, nk_argv, nk_strlen, nk_str_eq, nk_exit

%define OBUFSZ   4096
%define HELPCOL  32             ; help text starts at most in this column

section .rodata
s_colon:      db ": ", 0
s_usage:      db "usage: ", 0
s_hint1:      db "   (", 0
s_hint2:      db ": help)", 10, 0
s_options:    db 10, "Options:", 10, 0
s_unknown:    db "unknown option ", 0
s_option:     db "option ", 0
s_ambig:      db " is ambiguous:", 0
s_needs:      db " needs a value", 0
s_novalue:    db " takes no value", 0
s_quote:      db ": '", 0
s_isnot:      db "' is not ", 0
s_number:     db "a number", 0
s_size:       db "a size (like 4096, 10k, 2M, 1G)", 0
s_oneof:      db "one of: ", 0
s_range:      db "' is out of range (", 0
s_to:         db " to ", 0
s_atleast:    db "at least ", 0
s_full1:      db " given more than ", 0
s_full2:      db " times", 0
s_missing:    db "missing operand", 0
s_extra:      db "extra operand '", 0
s_order:      db "' must come before the options", 0
s_nomem:      db "out of memory", 0
s_help:       db "help", 0
s_version:    db "version", 0
s_help_text:  db "show this help and exit", 0
s_ver_text:   db "show the version and exit", 0
s_value:      db "VALUE", 0
s_minus:      db "-h", 0
s_dash2:      db "--", 0
s_commands:   db 10, "Commands:", 10, 0
s_nocmd:      db "missing command", 0
s_unkcmd:     db "unknown command '", 0
s_atmost:     db "at most ", 0

section .data
; the automatic -h/--help and --version entries (filled in by init)
help_entry:   db NK_OPT_HELP, 'h', 0, 0, 0, 0, 0, 0
              dq s_help, 0, 0, s_help_text, 0, 0, 0
ver_entry:    db NK_OPT_VERSION, 0, 0, 0, 0, 0, 0, 0
              dq s_version, 0, 0, s_ver_text, 0, 0, 0

section .bss
global nk_opts_count, nk_opts_list
nk_opts_count: resq 1
nk_opts_list:  resq 1
tab:        resq 1              ; the table being used
ntab:       resq 1              ; its entries
nvirt:      resq 1              ; automatic entries (0-2)
virt:       resq 2
longonly:   resq 1              ; 1: OPTS_LONG_ONLY
anyshort:   resq 1              ; 1: some entry has a short name
hascmd:     resq 1              ; 1: the table has commands
%define MAXPATH 8
npath:      resq 1              ; commands chosen so far (for the hint)
path:       resq MAXPATH        ; their names
argi:       resq 1              ; next argument to read
nm_ptr:     resq 1              ; the option as typed, for messages
nm_len:     resq 1
shortnm:    resb 8
ofd:        resq 1              ; output: fd, buffer, or just counting
olen:       resq 1
dry:        resq 1
drycount:   resq 1
obuf:       resb OBUFSZ

section .text
global nk_opts_parse, nk_opts_operand, nk_opts_help
global nk_opts_fail_begin, nk_opts_fail_end

; =============================================================================
; output
; =============================================================================

proc out_flush
    uses rbx
    xor ebx, ebx
    .while rbx u< qword [olen]
        mov rdx, [olen]
        sub rdx, rbx
        lea rsi, [obuf + rbx]
        sys_write qword [ofd], rsi, rdx
        .if rax == -EINTR
            .continue
        .endif
        .break rax <= 0                 ; nowhere to write to: give up
        add rbx, rax
    .endw
    mov qword [olen], 0
endproc

; out_mem(ptr, len) - add bytes (or only count them while dry)
proc out_mem, ptr, len
    uses rbx, r12
    .if qword [dry] != 0
        mov rax, [len]
        add [drycount], rax
        return
    .endif
    mov rbx, [ptr]
    mov r12, [len]
    .while r12 != 0
        .if qword [olen] == OBUFSZ
            invoke out_flush
        .endif
        mov rax, [olen]
        mov cl, [rbx]
        mov [obuf + rax], cl
        inc qword [olen]
        inc rbx
        dec r12
    .endw
endproc

proc out_str, text
    mov rdi, [text]
    call nk_strlen
    invoke out_mem, qword [text], rax
endproc

proc out_ch, value
    lea rax, [value]
    invoke out_mem, rax, 1
endproc

proc out_spaces, count
    .while qword [count] > 0
        invoke out_ch, ' '
        dec qword [count]
    .endw
endproc

proc out_udec, value
    local digits:24
    lea rcx, [digits + 24]
    mov rax, [value]
    mov r8d, 10
    .repeat
        xor edx, edx
        div r8
        add dl, '0'
        dec rcx
        mov [rcx], dl
    .until rax == 0
    lea rdx, [digits + 24]
    sub rdx, rcx
    invoke out_mem, rcx, rdx
endproc

; out_text(text) - a text that should end in a newline: add one if not
proc out_text, text
    invoke out_str, qword [text]
    mov rdi, [text]
    call nk_strlen
    mov rcx, [text]
    .if rax == 0 || byte [rcx + rax - 1] != 10
        invoke out_ch, 10
    .endif
endproc

; out_prog() - the program name: the first word of the usage line
proc out_prog
    mov rax, [tab]
    .if rax == 0
        return
    .endif
    mov rsi, [rax + NkOpts.usage]
    xor edx, edx
    .while byte [rsi + rdx] != 0 && byte [rsi + rdx] != ' ' && byte [rsi + rdx] != 10
        inc rdx
    .endw
    invoke out_mem, rsi, rdx
endproc

; out_path() - " CMD" for each command chosen so far
proc out_path
    uses rbx
    xor ebx, ebx
    .while rbx u< qword [npath]
        invoke out_ch, ' '
        invoke out_str, qword [path + rbx*8]
        inc rbx
    .endw
endproc

; out_sdec(value) - a signed number
proc out_sdec, value
    mov rax, [value]
    .if rax < 0
        invoke out_ch, '-'
        mov rax, [value]
        neg rax                         ; (INT_MIN stays 2^63: right unsigned)
        mov [value], rax
    .endif
    invoke out_udec, qword [value]
endproc

; out_dash() - "-" for OPTS_LONG_ONLY, else "--": the long option prefix
proc out_dash
    .if qword [longonly] != 0
        invoke out_ch, '-'
    .else
        invoke out_mem, s_dash2, 2
    .endif
endproc

; =============================================================================
; the table
; =============================================================================

; entry_at(k) -> rax = entry k (the table's, then the automatic ones)
proc entry_at, index
    mov rax, [index]
    .if rax u< qword [ntab]
        shl rax, 6
        add rax, [tab]
        add rax, NkOpts.entries
    .else
        sub rax, [ntab]
        mov rax, [virt + rax*8]
    .endif
endproc

; init(table) - count entries, decide on the automatic ones
proc init, table
    uses rbx, r12, r13, r14
    mov rbx, [table]
    mov [tab], rbx
    mov rax, [rbx + NkOpts.mode]
    and rax, OPTS_LONG_ONLY
    shr rax, 2
    mov [longonly], rax
    xor r12d, r12d                      ; entries
    mov r13d, 1                         ; 1: -h is free
    mov r14d, 3                         ; bit 0: --help free, 1: --version free
    mov qword [anyshort], 0
    mov qword [hascmd], 0
    lea rbx, [rbx + NkOpts.entries]
    .while byte [rbx + NkOpt.kind] != NK_OPT_END
        .if byte [rbx + NkOpt.kind] == NK_OPT_COMMAND
            mov qword [hascmd], 1
            inc r12
            add rbx, NkOpt_size
            .continue
        .endif
        .if byte [rbx + NkOpt.short] != 0
            mov qword [anyshort], 1
            .if byte [rbx + NkOpt.short] == 'h'
                xor r13d, r13d
            .endif
        .endif
        .if qword [rbx + NkOpt.long] != 0
            mov rdi, [rbx + NkOpt.long]
            mov rsi, s_help
            call nk_str_eq
            .if rax != 0
                and r14d, ~1
            .endif
            mov rdi, [rbx + NkOpt.long]
            mov rsi, s_version
            call nk_str_eq
            .if rax != 0
                and r14d, ~2
            .endif
        .endif
        inc r12
        add rbx, NkOpt_size
    .endw
    mov [ntab], r12
    mov qword [nvirt], 0
    ; -h / --help
    xor eax, eax
    .if r13 != 0
        mov al, 'h'
        mov qword [anyshort], 1
    .endif
    mov [help_entry + NkOpt.short], al
    xor eax, eax
    test r14d, 1
    .if !zero
        mov rax, s_help
    .endif
    mov [help_entry + NkOpt.long], rax
    .if byte [help_entry + NkOpt.short] != 0 || qword [help_entry + NkOpt.long] != 0
        mov rax, [nvirt]
        mov qword [virt + rax*8], help_entry
        inc qword [nvirt]
    .endif
    ; --version
    mov rax, [tab]
    and r14d, 2
    .if qword [rax + NkOpts.version] != 0 && r14 != 0
        mov rax, [nvirt]
        mov qword [virt + rax*8], ver_entry
        inc qword [nvirt]
    .endif
endproc

; needs_value(entry) -> rax = 1 if the option takes a value
proc needs_value, entry
    mov rcx, [entry]
    movzx eax, byte [rcx + NkOpt.kind]
    .if eax >= NK_OPT_NUMBER && eax <= NK_OPT_CALL
        return 1
    .endif
    return 0
endproc

; find_short(char) -> rax = entry or 0
proc find_short, char
    uses rbx, r12
    mov rax, [ntab]
    add rax, [nvirt]
    mov r12, rax
    xor ebx, ebx
    .while rbx u< r12
        invoke entry_at, rbx
        mov cl, [char]
        .if cl == byte [rax + NkOpt.short]
            return
        .endif
        inc rbx
    .endw
    return 0
endproc

; prefix_of(name, len, long) -> rax = 0 no match, 1 prefix, 2 exact
proc prefix_of, name, len, long
    mov rsi, [long]
    .if rsi == 0
        return 0
    .endif
    mov rdi, [name]
    xor ecx, ecx
    .while rcx u< qword [len]
        mov al, [rsi + rcx]
        .if al == 0 || al != byte [rdi + rcx]
            return 0
        .endif
        inc rcx
    .endw
    .if byte [rsi + rcx] == 0
        return 2
    .endif
    return 1
endproc

; find_long(name, len) -> rax = entry, 0 (unknown) or -1 (ambiguous)
proc find_long, name, len
    uses rbx, r12, r13, r14
    .if qword [len] == 0
        return 0
    .endif
    mov rax, [ntab]
    add rax, [nvirt]
    mov r12, rax
    xor ebx, ebx
    xor r13d, r13d                      ; prefix matches
    xor r14d, r14d                      ; the first of them
    .while rbx u< r12
        invoke entry_at, rbx
        mov r8, rax
        .if byte [r8 + NkOpt.kind] == NK_OPT_COMMAND
            inc rbx
            .continue
        .endif
        push r8
        push r8
        invoke prefix_of, qword [name], qword [len], qword [r8 + NkOpt.long]
        pop r8
        pop r8
        .if rax == 2
            mov rax, r8
            return
        .endif
        .if rax == 1
            .if r13 == 0
                mov r14, r8
            .endif
            inc r13
        .endif
        inc rbx
    .endw
    .if r13 == 1
        mov rax, r14
        return
    .endif
    .if r13 == 0
        return 0
    .endif
    return -1
endproc

; =============================================================================
; mistakes: "PROGRAM: ..." then the usage line, exit with the table's status
; =============================================================================

proc err_begin
    invoke out_flush
    mov qword [ofd], 2
    mov qword [dry], 0
    invoke out_prog
    invoke out_mem, s_colon, 2
endproc

proc err_end
    invoke out_ch, 10
    mov rax, [tab]
    .if rax != 0
        invoke out_str, s_usage
        mov rax, [tab]
        invoke out_str, qword [rax + NkOpts.usage]
        ; the hint: (PROGRAM -h: help), --help if -h is taken, none if
        ; the program took both
        .if byte [help_entry + NkOpt.short] != 0
            invoke out_str, s_hint1
            invoke out_prog
            invoke out_path
            invoke out_ch, ' '
            invoke out_str, s_minus
            invoke out_str, s_hint2
        .elseif qword [help_entry + NkOpt.long] != 0
            invoke out_str, s_hint1
            invoke out_prog
            invoke out_path
            invoke out_ch, ' '
            invoke out_dash
            invoke out_str, s_help
            invoke out_str, s_hint2
        .else
            invoke out_ch, 10
        .endif
    .endif
    invoke out_flush
    mov rax, [tab]
    mov edi, 2
    .if rax != 0
        mov rdi, [rax + NkOpts.status]
    .endif
    call nk_exit
endproc

; "option NAME" (as typed)
proc err_option
    invoke err_begin
    invoke out_str, s_option
    invoke out_mem, qword [nm_ptr], qword [nm_len]
endproc

proc e_unknown
    invoke err_begin
    invoke out_str, s_unknown
    invoke out_mem, qword [nm_ptr], qword [nm_len]
    invoke err_end
endproc

; e_ambiguous(name, len) - list the long options it could be
proc e_ambiguous, name, len
    uses rbx, r12
    invoke err_option
    invoke out_str, s_ambig
    mov rax, [ntab]
    add rax, [nvirt]
    mov r12, rax
    xor ebx, ebx
    .while rbx u< r12
        invoke entry_at, rbx
        mov r8, rax
        .if byte [r8 + NkOpt.kind] == NK_OPT_COMMAND
            inc rbx
            .continue
        .endif
        push r8
        push r8
        invoke prefix_of, qword [name], qword [len], qword [r8 + NkOpt.long]
        pop r8
        pop r8
        .if rax != 0
            push r8
            push r8
            invoke out_ch, ' '
            invoke out_dash
            pop r8
            pop r8
            invoke out_str, qword [r8 + NkOpt.long]
        .endif
        inc rbx
    .endw
    invoke err_end
endproc

proc e_needs
    invoke err_option
    invoke out_str, s_needs
    invoke err_end
endproc

proc e_novalue
    invoke err_option
    invoke out_str, s_novalue
    invoke err_end
endproc

; e_bad(value, what) - "option -j: 'x' is not a number"
proc e_bad, value, what
    invoke err_option
    invoke out_str, s_quote
    invoke out_str, qword [value]
    invoke out_str, s_isnot
    invoke out_str, qword [what]
    invoke err_end
endproc

; e_choice(value, words) - "... is not one of: a, b, c"
proc e_choice, value, words
    uses rbx
    invoke err_option
    invoke out_str, s_quote
    invoke out_str, qword [value]
    invoke out_str, s_isnot
    invoke out_str, s_oneof
    mov rbx, [words]
    .while byte [rbx] != 0
        .if byte [rbx] == '|'
            invoke out_ch, ','
            invoke out_ch, ' '
        .else
            movzx eax, byte [rbx]
            invoke out_ch, rax
        .endif
        inc rbx
    .endw
    invoke err_end
endproc

; e_srange(value, min, max) - the same, signed: "(-5 to 5)", "(at least
; -5)" if MAX is OPTS_INT_MAX, "(at most 5)" if MIN is OPTS_INT_MIN
proc e_srange, value, min, max
    invoke err_option
    invoke out_str, s_quote
    invoke out_str, qword [value]
    invoke out_str, s_range
    mov rax, OPTS_INT_MAX
    mov rcx, OPTS_INT_MIN
    .if qword [max] == rax
        invoke out_str, s_atleast
        invoke out_sdec, qword [min]
    .elseif qword [min] == rcx
        invoke out_str, s_atmost
        invoke out_sdec, qword [max]
    .else
        invoke out_sdec, qword [min]
        invoke out_str, s_to
        invoke out_sdec, qword [max]
    .endif
    invoke out_ch, ')'
    invoke err_end
endproc

; e_range(value, min, max) - "option -j: '0' is out of range (1 to 64)"
proc e_range, value, min, max
    invoke err_option
    invoke out_str, s_quote
    invoke out_str, qword [value]
    invoke out_str, s_range
    .if qword [max] == -1
        invoke out_str, s_atleast
        invoke out_udec, qword [min]
    .else
        invoke out_udec, qword [min]
        invoke out_str, s_to
        invoke out_udec, qword [max]
    .endif
    invoke out_ch, ')'
    invoke err_end
endproc

proc e_full, max
    invoke err_option
    invoke out_str, s_full1
    invoke out_udec, qword [max]
    invoke out_str, s_full2
    invoke err_end
endproc

; e_reason(text) - "option -size: TEXT" (from an opt_call function)
proc e_reason, text
    invoke err_option
    invoke out_mem, s_colon, 2
    invoke out_str, qword [text]
    invoke err_end
endproc

; =============================================================================
; values
; =============================================================================

; parse_number(text) -> rax = value, rdx = 1 ok / 0 not a number (also
; empty, or too big for 64 bits)
proc parse_number, text
    mov rsi, [text]
    xor eax, eax
    .if byte [rsi] == 0
        xor edx, edx
        return
    .endif
    .while byte [rsi] != 0
        movzx ecx, byte [rsi]
        sub ecx, '0'
        .if ecx u> 9
            xor edx, edx
            return
        .endif
        mov r8d, 10
        mul r8
        jc .bad
        add rax, rcx
        jc .bad
        inc rsi
    .endw
    mov edx, 1
    return
.bad:
    xor edx, edx
endproc

; parse_signed(text) -> rax = value, rdx = 1 ok / 0 not a number: an
; optional - or +, then digits; -2^63 to 2^63-1
proc parse_signed, text
    uses rbx
    mov rsi, [text]
    xor ebx, ebx                        ; 1: negative
    .if byte [rsi] == '-'
        mov ebx, 1
        inc rsi
    .elseif byte [rsi] == '+'
        inc rsi
    .endif
    invoke parse_number, rsi
    .if rdx == 0
        return
    .endif
    mov rcx, OPTS_INT_MIN               ; 2^63
    .if rbx != 0
        .if rax u> rcx
            xor edx, edx
            return
        .endif
        neg rax
    .else
        .if rax u>= rcx
            xor edx, edx
            return
        .endif
    .endif
    mov edx, 1
endproc

; parse_size(text) -> rax = bytes, rdx = 1 ok / 0 not a size
;   digits, then nothing or c (bytes), k/K (KiB), M/m (MiB), G/g (GiB),
;   T/t (TiB)
proc parse_size, text
    mov rsi, [text]
    xor eax, eax
    xor edi, edi                        ; digits seen
    .while 1
        movzx ecx, byte [rsi]
        sub ecx, '0'
        .break ecx u> 9
        mov r8d, 10
        mul r8
        jc .bad
        add rax, rcx
        jc .bad
        inc rsi
        inc rdi
    .endw
    .if rdi == 0
        jmp .bad
    .endif
    movzx edx, byte [rsi]
    xor ecx, ecx                        ; shift
    .if edx == 0
        jmp .ok
    .elseif edx == 'c'
    .elseif edx == 'k' || edx == 'K'
        mov ecx, 10
    .elseif edx == 'M' || edx == 'm'
        mov ecx, 20
    .elseif edx == 'G' || edx == 'g'
        mov ecx, 30
    .elseif edx == 'T' || edx == 't'
        mov ecx, 40
    .else
        jmp .bad
    .endif
    .if byte [rsi + 1] != 0
        jmp .bad
    .endif
    mov r8, -1
    shr r8, cl
    .if rax u> r8                       ; would not fit
        jmp .bad
    .endif
    shl rax, cl
.ok:
    mov edx, 1
    return
.bad:
    xor edx, edx
endproc

; choice_index(words, value) -> rax = index of value in "a|b|c", or -1
proc choice_index, words, value
    mov rsi, [words]
    xor eax, eax                        ; index
    .while 1
        mov rdi, [value]                ; compare one word
        .while byte [rsi] != 0 && byte [rsi] != '|'
            mov cl, [rsi]
            .break cl != byte [rdi]
            inc rsi
            inc rdi
        .endw
        .if byte [rdi] == 0
            .if byte [rsi] == 0 || byte [rsi] == '|'
                return                  ; rax = index
            .endif
        .endif
        .while byte [rsi] != 0 && byte [rsi] != '|'
            inc rsi                     ; skip the rest of the word
        .endw
        .if byte [rsi] == 0
            return -1
        .endif
        inc rsi
        inc rax
    .endw
endproc

; apply(entry, value) - the option was given (value: 0 if it takes none)
proc apply, entry, value
    uses rbx, r12
    mov rbx, [entry]
    mov r12, [rbx + NkOpt.var]
    movzx eax, byte [rbx + NkOpt.kind]
    .if eax == NK_OPT_FLAG
        mov rax, [rbx + NkOpt.a]
        mov [r12], rax
    .elseif eax == NK_OPT_COUNT
        inc qword [r12]
    .elseif eax == NK_OPT_NUMBER
      test byte [rbx + NkOpt.flags], NK_OPTF_SIGNED
      .if !zero
        invoke parse_signed, qword [value]
        .if rdx == 0
            invoke e_bad, qword [value], s_number
        .endif
        .if rax < qword [rbx + NkOpt.a] || rax > qword [rbx + NkOpt.c]
            invoke e_srange, qword [value], qword [rbx + NkOpt.a], qword [rbx + NkOpt.c]
        .endif
      .else
        invoke parse_number, qword [value]
        .if rdx == 0
            invoke e_bad, qword [value], s_number
        .endif
        .if rax u< qword [rbx + NkOpt.a] || rax u> qword [rbx + NkOpt.c]
            invoke e_range, qword [value], qword [rbx + NkOpt.a], qword [rbx + NkOpt.c]
        .endif
      .endif
        mov [r12], rax
    .elseif eax == NK_OPT_SIZE
        invoke parse_size, qword [value]
        .if rdx == 0
            invoke e_bad, qword [value], s_size
        .endif
        mov [r12], rax
    .elseif eax == NK_OPT_STRING
        mov rax, [value]
        mov [r12], rax
    .elseif eax == NK_OPT_LIST
        mov rax, [r12]                  ; the count
        .if rax u>= qword [rbx + NkOpt.c]
            invoke e_full, qword [rbx + NkOpt.c]
        .endif
        mov rcx, [rbx + NkOpt.a]
        mov rdx, [value]
        mov [rcx + rax*8], rdx
        inc qword [r12]
    .elseif eax == NK_OPT_CHOICE
        invoke choice_index, qword [rbx + NkOpt.a], qword [value]
        .if rax == -1
            invoke e_choice, qword [value], qword [rbx + NkOpt.a]
        .endif
        mov [r12], rax
    .elseif eax == NK_OPT_CALL || eax == NK_OPT_CALL0
        mov rdi, [value]
        mov r11, [rbx + NkOpt.a]
        ccall_raw r11                   ; (ccall would zero rax first)
        .if rax != 0
            invoke e_reason, rax
        .endif
    .elseif eax == NK_OPT_HELP
        invoke nk_opts_help, qword [tab]
        mov edi, 0
        call nk_exit
    .elseif eax == NK_OPT_VERSION
        invoke out_flush
        mov qword [ofd], 1
        mov rax, [tab]
        invoke out_text, qword [rax + NkOpts.version]
        invoke out_flush
        mov edi, 0
        call nk_exit
    .endif
endproc

; next_arg() -> rax = the next argument (a value), or 0
proc next_arg
    mov rax, [argi]
    .if rax u>= qword [nk_argc]
        return 0
    .endif
    inc qword [argi]
    mov rcx, [nk_argv]
    mov rax, [rcx + rax*8]
endproc

; take(entry, value, has) - apply, fetching the value from the next
; argument if the option needs one and has none (an optional value: the
; table's value instead)
proc take, entry, value, has
    invoke needs_value, qword [entry]
    .if rax != 0
        mov rcx, [entry]
        movzx eax, byte [rcx + NkOpt.flags]
        and eax, NK_OPTF_OPTIONAL
        .if qword [has] == 0 && rax != 0
            mov rax, [rcx + NkOpt.b]
            mov [value], rax
        .elseif qword [has] == 0
            invoke next_arg
            .if rax == 0
                invoke e_needs
            .endif
            mov [value], rax
        .endif
    .else
        .if qword [has] != 0
            invoke e_novalue
        .endif
        mov qword [value], 0
    .endif
    invoke apply, qword [entry], qword [value]
endproc

; do_long(arg, dashes) - "--name", "--name=value" (dashes = 1 or 2)
proc do_long, text, dashes
    uses rbx, r12
    mov rbx, [text]
    add rbx, [dashes]                   ; the name
    xor r12d, r12d
    .while byte [rbx + r12] != 0 && byte [rbx + r12] != '='
        inc r12
    .endw
    mov rax, [text]
    mov [nm_ptr], rax
    mov rax, r12
    add rax, [dashes]
    mov [nm_len], rax
    invoke find_long, rbx, r12
    .if rax == 0
        invoke e_unknown
    .endif
    .if rax == -1
        invoke e_ambiguous, rbx, r12
    .endif
    .if byte [rbx + r12] == '='
        lea rcx, [rbx + r12 + 1]
        invoke take, rax, rcx, 1
    .else
        invoke take, rax, 0, 0
    .endif
endproc

; do_short(letters) - "il", "j4", "j" (then 4 is the next argument)
proc do_short, letters
    uses rbx
    mov rbx, [letters]
    .while byte [rbx] != 0
        mov byte [shortnm], '-'
        mov al, [rbx]
        mov [shortnm + 1], al
        mov qword [nm_ptr], shortnm
        mov qword [nm_len], 2
        movzx eax, byte [rbx]
        invoke find_short, rax
        .if rax == 0
            invoke e_unknown
        .endif
        push rax
        push rax
        invoke needs_value, rax
        mov rcx, rax
        pop rax
        pop rax
        .if rcx != 0
            .if byte [rbx + 1] != 0
                lea rcx, [rbx + 1]
                invoke take, rax, rcx, 1
            .else
                invoke take, rax, 0, 0
            .endif
            return
        .endif
        invoke take, rax, 0, 0
        inc rbx
    .endw
endproc

; do_single(arg) - OPTS_LONG_ONLY, as getopt_long_only: "-x" alone is the
; short option x if there is one; else "-name" is a long option (also
; shortened), else short letters if the first one is a short option
proc do_single, text
    uses rbx, r12
    mov rbx, [text]
    inc rbx
    .if byte [rbx + 1] == 0
        movzx eax, byte [rbx]
        invoke find_short, rax
        .if rax != 0
            invoke do_short, rbx
            return
        .endif
    .endif
    xor r12d, r12d
    .while byte [rbx + r12] != 0 && byte [rbx + r12] != '='
        inc r12
    .endw
    invoke find_long, rbx, r12
    .if rax != 0                        ; found, or ambiguous (reported)
        invoke do_long, qword [text], 1
        return
    .endif
    movzx eax, byte [rbx]
    invoke find_short, rax
    .if rax != 0
        invoke do_short, rbx
        return
    .endif
    mov rax, [text]
    mov [nm_ptr], rax
    lea rax, [r12 + 1]
    mov [nm_len], rax
    invoke e_unknown
endproc

; =============================================================================
; nk_opts_parse(table) -> rax = number of operands, rdx = their array
; =============================================================================
; find_cmd(name) -> rax = the command's number in the table, or -1;
; rdx = its entry
proc find_cmd, name
    uses rbx, r12, r13
    mov rbx, [tab]
    lea rbx, [rbx + NkOpts.entries]
    xor r12d, r12d                      ; command number
    .while byte [rbx + NkOpt.kind] != NK_OPT_END
        .if byte [rbx + NkOpt.kind] == NK_OPT_COMMAND
            mov rdi, [rbx + NkOpt.long]
            mov rsi, [name]
            call nk_str_eq
            .if rax != 0
                mov rax, r12
                mov rdx, rbx
                return
            .endif
            inc r12
        .endif
        add rbx, NkOpt_size
    .endw
    mov rax, -1
    xor edx, edx
endproc

; start_table(table) - read the next arguments with this table
proc start_table, table
    invoke init, qword [table]
    mov rax, [tab]
    mov qword [rax + NkOpts.command], -1
endproc

proc nk_opts_parse, table
    uses rbx, r12, r13, r14, r15
    local seen, stopped, order
    mov qword [npath], 0
    invoke start_table, qword [table]
    ; room for every argument, and a 0 after them
    mov rsi, [nk_argc]
    lea rsi, [rsi*8 + 8 + 4095]
    and rsi, -4096
    sys_mmap 0, rsi, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0
    .if rax u>= -4095
        invoke err_begin
        invoke out_str, s_nomem
        invoke err_end
    .endif
    mov r15, rax                        ; the operands
    xor r14d, r14d                      ; how many
    mov qword [argi], 1
.table:                                 ; (again for a command's table)
    mov rax, [tab]
    mov rax, [rax + NkOpts.mode]
    and rax, 3
    mov [order], rax
    mov qword [seen], 0
    mov qword [stopped], 0
    .while 1
        invoke next_arg
        .break rax == 0
        mov r12, rax
        .if qword [stopped] != 0 || byte [r12] != '-' || byte [r12 + 1] == 0
            ; an operand: in a table with commands, the command
            .if qword [hascmd] != 0
                invoke find_cmd, r12
                .if rax == -1
                    invoke err_begin
                    invoke out_str, s_unkcmd
                    invoke out_str, r12
                    invoke out_ch, 39
                    invoke err_end
                .endif
                mov rbx, rdx
                mov rcx, [tab]
                mov [rcx + NkOpts.command], rax
                mov rax, [npath]
                .if rax u< MAXPATH
                    mov [path + rax*8], r12
                    inc qword [npath]
                .endif
                invoke start_table, qword [rbx + NkOpt.var]
                jmp .table
            .endif
            .if qword [order] == OPTS_OPERANDS_FIRST && qword [seen] != 0 && qword [stopped] == 0
                invoke err_begin
                invoke out_ch, 39
                invoke out_str, r12
                invoke out_str, s_order
                invoke err_end
            .endif
            mov [r15 + r14*8], r12
            inc r14
            .if qword [order] == OPTS_IN_ORDER
                mov qword [stopped], 1
            .endif
            .continue
        .endif
        .if byte [r12 + 1] == '-' && byte [r12 + 2] == 0
            mov qword [stopped], 1      ; "--": the rest are operands
            .continue
        .endif
        mov qword [seen], 1
        .if byte [r12 + 1] == '-'
            invoke do_long, r12, 2
        .elseif qword [longonly] != 0
            invoke do_single, r12
        .else
            lea rax, [r12 + 1]
            invoke do_short, rax
        .endif
    .endw
    .if qword [hascmd] != 0
        invoke err_begin
        invoke out_str, s_nocmd
        invoke err_end
    .endif
    mov qword [r15 + r14*8], 0
    ; how many operands
    mov rbx, [tab]
    .if r14 u< qword [rbx + NkOpts.min]
        invoke err_begin
        invoke out_str, s_missing
        invoke err_end
    .endif
    mov rax, [rbx + NkOpts.max]
    .if rax != -1 && r14 u> rax
        invoke err_begin
        invoke out_str, s_extra
        mov rax, [rbx + NkOpts.max]
        invoke out_str, qword [r15 + rax*8]
        invoke out_ch, 39
        invoke err_end
    .endif
    mov [rbx + NkOpts.count], r14
    mov [rbx + NkOpts.list], r15
    mov [nk_opts_count], r14
    mov [nk_opts_list], r15
    mov rax, r14
    mov rdx, r15
    mov rcx, rbx
endproc

; nk_opts_operand(i) -> rax = operand i, or 0
nk_opts_operand:
    xor eax, eax
    cmp rdi, [nk_opts_count]
    jae .none
    mov rax, [nk_opts_list]
    mov rax, [rax + rdi*8]
.none:
    ret

; =============================================================================
; help
; =============================================================================

; meta_of(entry) -> rax = the value's name, or 0 if it takes no value
proc meta_of, entry
    mov rcx, [entry]
    invoke needs_value, rcx
    .if rax == 0
        return 0
    .endif
    mov rcx, [entry]
    .if byte [rcx + NkOpt.kind] == NK_OPT_CHOICE
        mov rax, [rcx + NkOpt.a]
        return
    .endif
    mov rax, [rcx + NkOpt.meta]
    .if rax == 0
        mov rax, s_value
    .endif
endproc

; left(entry) - "  -j, --jobs=N" (the left column)
proc left, entry
    uses rbx, r12
    mov rbx, [entry]
    invoke out_ch, ' '
    invoke out_ch, ' '
    .if byte [rbx + NkOpt.short] != 0
        invoke out_ch, '-'
        movzx eax, byte [rbx + NkOpt.short]
        invoke out_ch, rax
        .if qword [rbx + NkOpt.long] != 0
            invoke out_ch, ','
            invoke out_ch, ' '
        .endif
    .elseif qword [anyshort] != 0 && qword [longonly] == 0
        invoke out_spaces, 4            ; line the long names up            ; line the long names up
    .endif
    .if qword [rbx + NkOpt.long] != 0
        invoke out_dash
        invoke out_str, qword [rbx + NkOpt.long]
    .endif
    invoke meta_of, rbx
    mov r12, rax
    .if r12 != 0
        movzx eax, byte [rbx + NkOpt.flags]
        and eax, NK_OPTF_OPTIONAL
        .if rax != 0                    ; -c[WHEN], --color[=WHEN]
            invoke out_ch, '['
            .if qword [rbx + NkOpt.long] != 0
                invoke out_ch, '='
            .endif
            invoke out_str, r12
            invoke out_ch, ']'
        .else
            .if qword [rbx + NkOpt.long] != 0 && qword [longonly] == 0
                invoke out_ch, '='
            .else
                invoke out_ch, ' '
            .endif
            invoke out_str, r12
        .endif
    .endif
endproc

; width(entry) -> rax = columns of its left column
proc width, entry
    mov qword [dry], 1
    mov qword [drycount], 0
    invoke left, qword [entry]
    mov qword [dry], 0
    mov rax, [drycount]
endproc

; out_helptext(text, col) - a help text whose further lines start in
; column col, and a newline
proc out_helptext, text, col
    uses rbx
    mov rbx, [text]
    .while byte [rbx] != 0
        movzx eax, byte [rbx]
        invoke out_ch, rax
        .if byte [rbx] == 10 && byte [rbx + 1] != 0
            invoke out_spaces, qword [col]
        .endif
        inc rbx
    .endw
    mov rax, [text]
    .if rbx == rax || byte [rbx - 1] != 10
        invoke out_ch, 10
    .endif
endproc

; is_cmd(index) -> rax = 1 if entry index is a command
proc is_cmd, index
    invoke entry_at, qword [index]
    .if byte [rax + NkOpt.kind] == NK_OPT_COMMAND
        return 1
    .endif
    return 0
endproc

proc nk_opts_help, table
    uses rbx, r12, r13, r14, r15
    invoke init, qword [table]
    invoke out_flush
    mov qword [ofd], 1
    mov rbx, [tab]
    invoke out_str, s_usage
    invoke out_text, qword [rbx + NkOpts.usage]
    .if qword [rbx + NkOpts.desc] != 0
        invoke out_text, qword [rbx + NkOpts.desc]
    .endif
    invoke out_str, s_options
    ; the column for the help texts
    mov r12, [ntab]
    add r12, [nvirt]
    xor r13d, r13d                      ; widest left column
    xor r14d, r14d
    .while r14 u< r12
        invoke is_cmd, r14
        .if rax == 0
            invoke entry_at, r14
            invoke width, rax
            .if rax u> r13 && rax u<= HELPCOL - 2   ; too wide ones do not count
                mov r13, rax
            .endif
        .endif
        inc r14
    .endw
    add r13, 2
    xor r14d, r14d
    .while r14 u< r12
        invoke is_cmd, r14
        .if rax != 0
            inc r14
            .continue
        .endif
        invoke entry_at, r14
        mov rbx, rax
        invoke left, rbx
        mov r15, [rbx + NkOpt.help]
        .if byte [r15] != 0
            invoke width, rbx
            lea rcx, [rax + 2]
            .if rcx u> r13              ; too wide: the help on the next line
                invoke out_ch, 10
                invoke out_spaces, r13
            .else
                mov rcx, r13
                sub rcx, rax
                invoke out_spaces, rcx
            .endif
            invoke out_helptext, r15, r13
        .else
            invoke out_ch, 10
        .endif
        inc r14
    .endw
    ; the commands: "  NAME  HELP", in a column of their own
    .if qword [hascmd] != 0
        invoke out_str, s_commands
        xor r13d, r13d                  ; longest name
        xor r14d, r14d
        .while r14 u< r12
            invoke is_cmd, r14
            .if rax != 0
                invoke entry_at, r14
                mov rdi, [rax + NkOpt.long]
                call nk_strlen
                .if rax u> r13 && rax u<= HELPCOL - 4
                    mov r13, rax
                .endif
            .endif
            inc r14
        .endw
        add r13, 4                      ; the column of the help texts
        xor r14d, r14d
        .while r14 u< r12
            invoke is_cmd, r14
            .if rax != 0
                invoke entry_at, r14
                mov rbx, rax
                invoke out_spaces, 2
                invoke out_str, qword [rbx + NkOpt.long]
                mov rdi, [rbx + NkOpt.long]
                call nk_strlen
                lea rcx, [rax + 4]
                mov r15, [rbx + NkOpt.help]
                .if byte [r15] == 0
                    invoke out_ch, 10
                .else
                    .if rcx u> r13
                        invoke out_ch, 10
                        invoke out_spaces, r13
                    .else
                        mov rcx, r13
                        sub rcx, rax
                        sub rcx, 2
                        invoke out_spaces, rcx
                    .endif
                    invoke out_helptext, r15, r13
                .endif
            .endif
            inc r14
        .endw
    .endif
    mov rbx, [tab]
    .if qword [rbx + NkOpts.epilog] != 0
        invoke out_ch, 10
        invoke out_text, qword [rbx + NkOpts.epilog]
    .endif
    invoke out_flush
endproc

; =============================================================================
; opts_fail
; =============================================================================

; nk_opts_fail_begin - "PROGRAM: " on stderr; every register kept (the
; arguments of the eprint that follows may be in any of them)
nk_opts_fail_begin:
    push rax
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    push rbp
    mov rbp, rsp
    and rsp, -16
    call err_begin
    call out_flush
    mov rsp, rbp
    pop rbp
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    pop rax
    ret

nk_opts_fail_end:
    and rsp, -16
    call err_end                        ; does not come back
