; =============================================================================
;  lib/fmt.asm - formatted output (print / eprint / fprint / sprint)  (nasmkit)
; =============================================================================
;  long nk_vfprint(int fd, const char *fmt, const long *args, long nargs)
;      format, writing to fd; rax = bytes written or -errno
;  long nk_vsprint(char *buf, long size, const char *fmt, const long *args,
;                  long nargs)
;      format into buf (always NUL-terminated if size > 0, truncated if
;      needed); rax = length of the full result (excluding the NUL), so
;      rax >= size means it was truncated
;  long nk_vbprint(NkBuf *b, const char *fmt, const long *args, long nargs)
;      format onto the end of a growable buffer (buf.inc), growing it as
;      needed; rax = bytes appended
;
;  args points to nargs qwords, one per conversion (%S takes two: pointer,
;  length). Conversions:  %d %i %u %x %X %o %b %c %s %S %p %f %e %%
;  with optional flags - 0 + (space), width, and .precision.
;  Escapes in the format: \n \t \r \e \\ \0 (so plain "..." strings work).
;
;  Only system calls: works with or without libc. Uses SSE2 for %f/%e.
; =============================================================================

%include "syscalls.inc"

%define SINK_CHUNK 512          ; print: write() every 512 bytes

struc Sink
  .buf:    resq 1               ; where bytes go
  .len:    resq 1               ; bytes in buf now
  .cap:    resq 1               ; capacity of buf (for sprint: size - 1)
  .fd:     resq 1               ; >= 0: flush to this fd when full; -1: string;
                                ; -2: grow the NkBuf at .nkbuf
  .total:  resq 1               ; bytes produced in all
  .err:    resq 1               ; first write error (-errno) or 0
  .nkbuf:  resq 1               ; fd -2: the NkBuf (its len is kept in .len)
endstruc

; NkBuf fields (as in buf.inc)
%define NKBUF_DATA 0
%define NKBUF_LEN  8
%define NKBUF_CAP  16
%define SINK_GROW  -2

; spec flags (r14 low bits)
%define F_LEFT  1
%define F_ZERO  2
%define F_PLUS  4
%define F_SPACE 8
%define F_PREC  16              ; a precision was given

section .rodata
digits_lc:  db "0123456789abcdef"
digits_uc:  db "0123456789ABCDEF"
str_null:   db "(null)", 0
str_nan:    db "nan"
str_inf:    db "inf"
str_missing: db "(missing arg)"
str_missing_len equ $ - str_missing
align 8
dbl_ten:    dq 10.0
dbl_one:    dq 1.0
dbl_2p63:   dq 9223372036854775808.0
dbl_half:   dq 0.5
dbl_split:  dq 134217729.0           ; 2^27 + 1, for splitting a double

section .text
global nk_vfprint, nk_vsprint, nk_vbprint
extern nk_buf_reserve

; -----------------------------------------------------------------------------
; nk_vfprint(fd, fmt, args, nargs)
; -----------------------------------------------------------------------------
nk_vfprint:
    push rbp
    mov rbp, rsp
    sub rsp, Sink_size + SINK_CHUNK
    and rsp, -16
    lea rax, [rsp + Sink_size]          ; (fmt, args, nargs stay in rsi, rdx, rcx)
    mov [rsp + Sink.buf], rax
    mov qword [rsp + Sink.len], 0
    mov qword [rsp + Sink.cap], SINK_CHUNK
    mov [rsp + Sink.fd], rdi
    mov qword [rsp + Sink.total], 0
    mov qword [rsp + Sink.err], 0
    mov rdi, rsp
    call format                         ; (sink, fmt, args, nargs)
    mov rdi, rsp
    call sink_flush
    mov rax, [rsp + Sink.err]
    test rax, rax
    jnz .done
    mov rax, [rsp + Sink.total]
.done:
    leave
    ret

; -----------------------------------------------------------------------------
; nk_vsprint(buf, size, fmt, args, nargs)
; -----------------------------------------------------------------------------
nk_vsprint:
    push rbp
    mov rbp, rsp
    sub rsp, Sink_size
    and rsp, -16
    mov [rsp + Sink.buf], rdi
    mov qword [rsp + Sink.len], 0
    lea rax, [rsi - 1]                  ; room for the NUL
    test rsi, rsi
    jg .cap_ok
    xor eax, eax                        ; size 0: nothing may be written
.cap_ok:
    mov [rsp + Sink.cap], rax
    mov qword [rsp + Sink.fd], -1
    mov qword [rsp + Sink.total], 0
    mov qword [rsp + Sink.err], 0
    push rsi                            ; keep size
    push rdi                            ; keep buf
    mov rdi, rsp
    add rdi, 16                         ; sink
    mov rsi, rdx                        ; fmt
    mov rdx, rcx                        ; args
    mov rcx, r8                         ; nargs
    call format
    pop rdi
    pop rsi
    test rsi, rsi
    jle .no_nul
    mov rax, [rsp + Sink.len]
    mov byte [rdi + rax], 0
.no_nul:
    mov rax, [rsp + Sink.total]
    leave
    ret

; -----------------------------------------------------------------------------
; nk_vbprint(nkbuf, fmt, args, nargs) - the sink writes straight into the
;   NkBuf's memory and grows it when full (sink_grow)
; -----------------------------------------------------------------------------
nk_vbprint:
    push rbp
    mov rbp, rsp
    sub rsp, Sink_size
    and rsp, -16
    mov [rsp + Sink.nkbuf], rdi
    mov rax, [rdi + NKBUF_DATA]
    mov [rsp + Sink.buf], rax
    mov rax, [rdi + NKBUF_LEN]
    mov [rsp + Sink.len], rax
    mov rax, [rdi + NKBUF_CAP]
    mov [rsp + Sink.cap], rax
    mov qword [rsp + Sink.fd], SINK_GROW
    mov qword [rsp + Sink.total], 0
    mov qword [rsp + Sink.err], 0
    mov rdi, rsp
    call format                         ; (sink, fmt, args, nargs)
    mov rdi, [rsp + Sink.nkbuf]
    mov rax, [rsp + Sink.len]
    mov [rdi + NKBUF_LEN], rax
    mov rax, [rsp + Sink.total]
    leave
    ret

; sink_grow(sink in rbx): make room in the NkBuf for more bytes; preserves
;   every register except rax (putc's promise)
sink_grow:
    push rcx
    push rdx
    push rsi
    push rdi
    push r8
    push r9
    push r10
    push r11
    mov rdi, [rbx + Sink.nkbuf]
    mov rax, [rbx + Sink.len]
    mov [rdi + NKBUF_LEN], rax
    mov esi, 1
    call nk_buf_reserve                 ; grows (doubling) or stops the program
    mov rdi, [rbx + Sink.nkbuf]
    mov rax, [rdi + NKBUF_DATA]
    mov [rbx + Sink.buf], rax
    mov rax, [rdi + NKBUF_CAP]
    mov [rbx + Sink.cap], rax
    pop r11
    pop r10
    pop r9
    pop r8
    pop rdi
    pop rsi
    pop rdx
    pop rcx
    ret

; -----------------------------------------------------------------------------
; sink_flush(sink in rdi) - write buffered bytes to the fd (if any)
;   clobbers rax, rcx, rdx, rsi, r11
; -----------------------------------------------------------------------------
sink_flush:
    cmp qword [rdi + Sink.fd], 0
    jl .done
    push rbx
    push r12
    mov rbx, rdi
    mov r12, [rbx + Sink.buf]           ; next byte to write
.again:
    mov rdx, [rbx + Sink.len]
    test rdx, rdx
    jz .out
    mov rdi, [rbx + Sink.fd]
    mov rsi, r12
    mov eax, SYS_write
    syscall
    cmp rax, -EINTR
    je .again                           ; interrupted by a signal: retry
    test rax, rax
    jle .error
    add r12, rax
    sub [rbx + Sink.len], rax
    jmp .again
.error:
    cmp qword [rbx + Sink.err], 0
    jne .drop
    mov [rbx + Sink.err], rax
.drop:
    mov qword [rbx + Sink.len], 0       ; give up on this chunk
.out:
    mov rdi, rbx
    pop r12
    pop rbx
.done:
    ret

; -----------------------------------------------------------------------------
; putc: emit byte al to the sink in rbx.  Preserves all registers but rax.
; -----------------------------------------------------------------------------
putc:
    inc qword [rbx + Sink.total]
    push rcx
    mov rcx, [rbx + Sink.len]
    cmp rcx, [rbx + Sink.cap]
    jb .store
    cmp qword [rbx + Sink.fd], 0
    jl .no_fd
    push rax
    push rdx
    push rsi
    push rdi
    push r11
    mov rdi, rbx
    call sink_flush
    pop r11
    pop rdi
    pop rsi
    pop rdx
    pop rax
    xor ecx, ecx
.store:
    push rdx
    mov rdx, [rbx + Sink.buf]
    mov [rdx + rcx], al
    pop rdx
    inc qword [rbx + Sink.len]
.full:
    pop rcx
    ret
.no_fd:
    cmp qword [rbx + Sink.fd], SINK_GROW
    jne .full                           ; string sink: count, don't store
    push rax
    call sink_grow
    pop rax
    jmp .store

; emit rcx bytes from rsi (rcx > 0 or 0).  Preserves all but rax, rcx, rsi.
put_bytes:
    test rcx, rcx
    jz .done
.loop:
    mov al, [rsi]
    call putc
    inc rsi
    dec rcx
    jnz .loop
.done:
    ret

; emit rcx copies of byte al.  Preserves all but rcx.
put_repeat:
    test rcx, rcx
    jle .done
    push rax
.loop:
    mov al, [rsp]
    call putc
    dec rcx
    jnz .loop
    pop rax
.done:
    ret

; -----------------------------------------------------------------------------
; format(sink rdi, fmt rsi, args rdx, nargs rcx)
;   rbx = sink, r12 = fmt cursor, r13 = next arg, rbp = args end,
;   r14 = flags, r15 = width, [rsp] = precision
; -----------------------------------------------------------------------------
format:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88                         ; 0: precision, 8: scratch digits (72)
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    lea rbp, [rdx + rcx*8]
.next:
    movzx eax, byte [r12]
    inc r12
    test al, al
    jz .end
    cmp al, '\'
    je .escape
    cmp al, '%'
    je .spec
.literal:
    call putc
    jmp .next

.escape:
    movzx eax, byte [r12]
    test al, al
    jz .lone_backslash
    inc r12
    cmp al, 'n'
    jne .e1
    mov al, 10
    jmp .literal
.e1:cmp al, 't'
    jne .e2
    mov al, 9
    jmp .literal
.e2:cmp al, 'r'
    jne .e3
    mov al, 13
    jmp .literal
.e3:cmp al, 'e'
    jne .e4
    mov al, 27
    jmp .literal
.e4:cmp al, '0'
    jne .literal                        ; \\ and unknown: the char itself
    xor eax, eax
    jmp .literal
.lone_backslash:
    mov al, '\'
    jmp .literal

.spec:
    xor r14d, r14d                      ; flags
    xor r15d, r15d                      ; width
    mov qword [rsp], 0                  ; precision
.flags:
    movzx eax, byte [r12]
    cmp al, '-'
    jne .f1
    or r14d, F_LEFT
    inc r12
    jmp .flags
.f1:cmp al, '0'
    jne .f2
    or r14d, F_ZERO
    inc r12
    jmp .flags
.f2:cmp al, '+'
    jne .f3
    or r14d, F_PLUS
    inc r12
    jmp .flags
.f3:cmp al, ' '
    jne .width
    or r14d, F_SPACE
    inc r12
    jmp .flags
.width:
    movzx eax, byte [r12]
    sub eax, '0'
    cmp eax, 9
    ja .dot
    imul r15, r15, 10
    add r15, rax
    inc r12
    jmp .width
.dot:
    cmp byte [r12], '.'
    jne .conv
    inc r12
    or r14d, F_PREC
.prec:
    movzx eax, byte [r12]
    sub eax, '0'
    cmp eax, 9
    ja .conv
    mov rcx, [rsp]
    imul rcx, rcx, 10
    add rcx, rax
    mov [rsp], rcx
    inc r12
    jmp .prec
.conv:
    movzx eax, byte [r12]
    test al, al
    jz .end                             ; format ended inside a spec
    inc r12
    cmp al, '%'
    je .literal
    ; every other conversion takes an argument
    cmp r13, rbp
    jae .missing
    cmp al, 'd'
    je .conv_d
    cmp al, 'i'
    je .conv_d
    cmp al, 'u'
    je .conv_u
    cmp al, 'x'
    je .conv_x
    cmp al, 'X'
    je .conv_X
    cmp al, 'o'
    je .conv_o
    cmp al, 'b'
    je .conv_b
    cmp al, 'p'
    je .conv_p
    cmp al, 'c'
    je .conv_c
    cmp al, 's'
    je .conv_s
    cmp al, 'S'
    je .conv_S
    cmp al, 'f'
    je .conv_f
    cmp al, 'e'
    je .conv_e
    ; unknown conversion: print it as text
    push rax
    mov al, '%'
    call putc
    pop rax
    jmp .literal

.missing:
    lea rsi, [str_missing]
    mov ecx, str_missing_len
    call put_bytes
    jmp .next

; ---- integers: build digits backwards in the scratch area, then emit_num
.conv_d:
    mov rax, [r13]
    add r13, 8
    xor r8d, r8d                        ; sign char
    test rax, rax
    jns .d_pos
    neg rax                             ; (INT64_MIN stays 2^63 as unsigned: ok)
    mov r8d, '-'
    jmp .d_digits
.d_pos:
    test r14d, F_PLUS
    jz .d_space
    mov r8d, '+'
    jmp .d_digits
.d_space:
    test r14d, F_SPACE
    jz .d_digits
    mov r8d, ' '
.d_digits:
    mov ecx, 10
    lea r9, [digits_lc]
    xor r10d, r10d                      ; no prefix
    jmp .num
.conv_u:
    mov rax, [r13]
    add r13, 8
    xor r8d, r8d
    mov ecx, 10
    lea r9, [digits_lc]
    xor r10d, r10d
    jmp .num
.conv_x:
    lea r9, [digits_lc]
    jmp .hex
.conv_X:
    lea r9, [digits_uc]
.hex:
    mov rax, [r13]
    add r13, 8
    xor r8d, r8d
    mov ecx, 16
    xor r10d, r10d
    jmp .num
.conv_p:
    mov rax, [r13]
    add r13, 8
    xor r8d, r8d
    mov ecx, 16
    lea r9, [digits_lc]
    mov r10d, 'x'                       ; "0x" prefix
    jmp .num
.conv_o:
    mov rax, [r13]
    add r13, 8
    xor r8d, r8d
    mov ecx, 8
    lea r9, [digits_lc]
    xor r10d, r10d
    jmp .num
.conv_b:
    mov rax, [r13]
    add r13, 8
    xor r8d, r8d
    mov ecx, 2
    lea r9, [digits_lc]
    xor r10d, r10d

; rax = magnitude, rcx = base, r9 = digit table, r8 = sign char or 0,
; r10 = 'x' for a "0x" prefix or 0
.num:
    lea rsi, [rsp + 80]                 ; end of scratch; digits go backwards
    mov rdi, rsi
.n_digit:
    xor edx, edx
    div rcx
    mov dl, [r9 + rdx]
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz .n_digit
    sub rdi, rsi                        ; rdi = digit count
    ; precision = minimum number of digits
    xor r11d, r11d                      ; leading zeros from precision
    test r14d, F_PREC
    jz .n_noprec
    mov rax, [rsp]
    sub rax, rdi
    jle .n_noprec
    mov r11, rax
.n_noprec:
    ; field length = sign + prefix + zeros + digits
    mov rax, rdi
    add rax, r11
    test r8d, r8d
    jz .n1
    inc rax
.n1:test r10d, r10d
    jz .n2
    add rax, 2
.n2:mov rcx, r15
    sub rcx, rax                        ; padding needed
    jg .n3
    xor ecx, ecx
.n3:
    ; right-aligned with spaces (no '-', and no '0' or a precision given)
    test r14d, F_LEFT
    jnz .n_sign
    test r14d, F_ZERO
    jz .n_spaces
    test r14d, F_PREC
    jz .n_sign                          ; '0' flag: pad with zeros after sign
.n_spaces:
    mov al, ' '
    push rcx
    call put_repeat
    pop rcx
    xor ecx, ecx
.n_sign:
    test r8d, r8d
    jz .n_prefix
    mov eax, r8d
    call putc
.n_prefix:
    test r10d, r10d
    jz .n_zeros
    mov al, '0'
    call putc
    mov eax, r10d
    call putc
.n_zeros:
    test r14d, F_LEFT
    jnz .n_prec_zeros
    mov al, '0'                         ; '0' flag padding (rcx is 0 otherwise)
    push rcx
    call put_repeat
    pop rcx
    xor ecx, ecx
.n_prec_zeros:
    push rcx
    mov rcx, r11
    mov al, '0'
    call put_repeat
    mov rcx, rdi
    call put_bytes                      ; rsi = first digit
    pop rcx
    mov al, ' '                         ; left-aligned: trailing spaces
    call put_repeat
    jmp .next

; ---- characters and strings
.conv_c:
    mov rax, [r13]
    add r13, 8
    mov [rsp + 8], al
    lea rsi, [rsp + 8]
    mov edi, 1
    jmp .str_emit
.conv_s:
    mov rsi, [r13]
    add r13, 8
    test rsi, rsi
    jnz .s_len
    lea rsi, [str_null]
.s_len:
    xor edi, edi                        ; strlen, bounded by precision
.s_scan:
    test r14d, F_PREC
    jz .s_noprec
    cmp rdi, [rsp]
    jae .str_emit
.s_noprec:
    cmp byte [rsi + rdi], 0
    je .str_emit
    inc rdi
    jmp .s_scan
.conv_S:                                ; pointer, length
    mov rsi, [r13]
    add r13, 8
    cmp r13, rbp
    jae .missing
    mov rdi, [r13]
    add r13, 8
    test r14d, F_PREC
    jz .str_emit
    cmp rdi, [rsp]
    jbe .str_emit
    mov rdi, [rsp]

; rsi = bytes, rdi = length: pad to width
.str_emit:
    mov rcx, r15
    sub rcx, rdi
    jg .se1
    xor ecx, ecx
.se1:
    test r14d, F_LEFT
    jnz .se_body
    mov al, ' '
    call put_repeat
    xor ecx, ecx
.se_body:
    push rcx
    mov rcx, rdi
    call put_bytes
    pop rcx
    mov al, ' '
    call put_repeat
    jmp .next

; ---- doubles: the argument is the 64-bit pattern of a double
.conv_e:
    or r14d, 0x100                      ; scientific
.conv_f:
    mov rax, [r13]
    add r13, 8
    test r14d, F_PREC
    jnz .f_prec
    mov qword [rsp], 6
.f_prec:
    cmp qword [rsp], 17
    jbe .f_prec_ok
    mov qword [rsp], 17
.f_prec_ok:
    call fmt_double                     ; builds text in scratch: rsi, rdi
    jmp .str_emit_num

; like .str_emit but honours the '0' flag (zeros after the sign)
.str_emit_num:
    mov rcx, r15
    sub rcx, rdi
    jg .sn1
    xor ecx, ecx
.sn1:
    test r14d, F_LEFT
    jnz .se_body
    test r14d, F_ZERO
    jz .sn_spaces
    ; zero padding goes after a leading sign
    mov al, [rsi]
    cmp al, '-'
    je .sn_sign
    cmp al, '+'
    je .sn_sign
    cmp al, ' '
    jne .sn_zero
.sn_sign:
    call putc
    inc rsi
    dec rdi
.sn_zero:
    mov al, '0'
    call put_repeat
    xor ecx, ecx
    jmp .se_body
.sn_spaces:
    mov al, ' '
    call put_repeat
    xor ecx, ecx
    jmp .se_body

.end:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; -----------------------------------------------------------------------------
; fmt_double: rax = double bits, [rsp+8] (caller's) = precision, r14 = flags
;   (0x100 = %e). Writes the text into the caller's scratch area and returns
;   rsi = start, rdi = length. Clobbers rax, rcx, rdx, r8-r11, xmm0-xmm3.
;   Called from format, so the caller's frame is at rsp + 8.
; -----------------------------------------------------------------------------
%define PREC  qword [rsp + 8]
%define SCR   rsp + 16               ; caller's scratch, 72 bytes
fmt_double:
    lea r8, [SCR]                       ; r8 = output cursor
    ; sign
    btr rax, 63
    jnc .positive
    mov byte [r8], '-'
    inc r8
    jmp .signed
.positive:
    test r14d, F_PLUS
    jz .pspace
    mov byte [r8], '+'
    inc r8
    jmp .signed
.pspace:
    test r14d, F_SPACE
    jz .signed
    mov byte [r8], ' '
    inc r8
.signed:
    ; nan / inf: exponent all ones
    mov rcx, rax
    shr rcx, 52
    cmp ecx, 0x7FF
    jne .finite
    mov rcx, rax
    shl rcx, 12
    lea rsi, [str_inf]
    jz .special
    lea rsi, [str_nan]
.special:
    and r14d, ~F_ZERO                   ; C pads nan/inf with spaces, not zeros
    mov ax, [rsi]
    mov [r8], ax
    mov al, [rsi + 2]
    mov [r8 + 2], al
    add r8, 3
    jmp .done
.finite:
    movq xmm0, rax                      ; |x|
    xor r9d, r9d                        ; decimal exponent (for %e)
    test r14d, 0x100
    jnz .scientific
    ; %f only works while the integer part fits in 63 bits
    ucomisd xmm0, [dbl_2p63]
    jb .fixed
    or r14d, 0x100                      ; too big: fall back to %e
.scientific:
    ; scale into [1, 10), counting the exponent
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1
    je .fixed                           ; 0.0
    movsd xmm2, [dbl_ten]
.sc_down:
    ucomisd xmm0, xmm2
    jb .sc_up
    divsd xmm0, xmm2
    inc r9
    jmp .sc_down
.sc_up:
    ucomisd xmm0, [dbl_one]
    jae .fixed
    mulsd xmm0, xmm2
    dec r9
    jmp .sc_up

.fixed:
    ; integer part and fraction:  ip = trunc(x), frac = round((x-ip)*10^p)
    cvttsd2si r10, xmm0                 ; ip
    cvtsi2sd xmm1, r10
    subsd xmm0, xmm1                    ; fraction in [0, 1)
    mov rcx, PREC
    mov r11d, 1                         ; 10^p as an integer
    movsd xmm3, [dbl_one]
    test rcx, rcx
    jz .scaled
.pow:
    imul r11, r11, 10
    mulsd xmm3, [dbl_ten]
    dec rcx
    jnz .pow
.scaled:
    ; Round frac * 10^p to an integer the way C does: by the exact value of
    ; the double, ties to even on the whole number.
    movsd xmm1, xmm0                    ; keep frac for the exactness check
    mulsd xmm0, xmm3                    ; scaled (may be rounded)
    cvttsd2si rdx, xmm0                 ; fl = trunc(scaled)
    cvtsi2sd xmm2, rdx
    subsd xmm0, xmm2                    ; d = scaled - fl  (exact)
    movsd xmm2, [dbl_half]
    ucomisd xmm0, xmm2
    ja .round_up
    jb .rounded
    ; d == 0.5 after rounding: is frac * 10^p really a tie? Its exact error
    ; (Dekker two-product, SSE2 only) tells whether it was above or below.
    call two_product_error              ; xmm1 = frac, xmm3 = 10^p -> xmm0 = err
    xorpd xmm2, xmm2
    ucomisd xmm0, xmm2
    ja .round_up
    jb .rounded
    ; a true tie: round to even (last digit: fl, or ip when p = 0)
    mov rax, rdx
    cmp qword PREC, 0
    jne .parity
    mov rax, r10
.parity:
    test al, 1
    jz .rounded
.round_up:
    inc rdx
.rounded:
    cmp rdx, r11
    jb .no_carry
    sub rdx, r11                        ; 0.9999.. rounded up: carry into ip
    inc r10
    test r14d, 0x100
    jz .no_carry
    cmp r10, 10                         ; 9.99e5 -> 10.0e5 -> 1.0e6
    jb .no_carry
    mov r10d, 1
    inc r9
.no_carry:
    mov r11, rdx                        ; r11 = fraction digits as an integer
    ; integer part
    mov rax, r10
    lea rdi, [SCR + 79]                 ; temp for digits (end of scratch)
    call .put_uint
    ; fraction: '.' and exactly PREC digits
    mov rcx, PREC
    test rcx, rcx
    jz .exponent
    mov byte [r8], '.'
    inc r8
    lea rsi, [SCR + 79]                 ; digits backwards from the end
    mov rax, r11
    mov r10d, 10
.frac_digit:
    xor edx, edx
    div r10
    add dl, '0'
    dec rsi
    mov [rsi], dl
    dec rcx
    jnz .frac_digit
    mov rcx, PREC
.frac_copy:
    mov al, [rsi]
    mov [r8], al
    inc rsi
    inc r8
    dec rcx
    jnz .frac_copy
.exponent:
    test r14d, 0x100
    jz .done
    mov byte [r8], 'e'
    mov byte [r8 + 1], '+'
    add r8, 2
    mov rax, r9
    test rax, rax
    jns .exp_pos
    mov byte [r8 - 1], '-'
    neg rax
.exp_pos:
    cmp rax, 10
    jae .exp_digits
    mov byte [r8], '0'                  ; at least two digits: e+05
    inc r8
.exp_digits:
    lea rdi, [SCR + 79]
    call .put_uint
.done:
    lea rsi, [SCR]
    mov rdi, r8
    sub rdi, rsi
    ret

; append unsigned rax in decimal at r8 (advances r8), using the bytes just
; below rdi as temp space; clobbers rax, rcx, rdx, rsi
.put_uint:
    mov rsi, rdi
    mov rcx, rdi
.pu_digit:
    push rcx
    mov ecx, 10
    xor edx, edx
    div rcx
    pop rcx
    add dl, '0'
    dec rsi
    mov [rsi], dl
    test rax, rax
    jnz .pu_digit
.pu_copy:
    cmp rsi, rcx
    jae .pu_done
    mov al, [rsi]
    mov [r8], al
    inc rsi
    inc r8
    jmp .pu_copy
.pu_done:
    ret

; two_product_error: xmm1 = a, xmm3 = b  ->  xmm0 = a*b - fl(a*b), exactly
;   (Veltkamp split + Dekker product). Clobbers xmm0, xmm2, xmm4-xmm7.
two_product_error:
    movsd xmm0, xmm1
    mulsd xmm0, xmm3                    ; p = fl(a*b)
    movsd xmm4, xmm1                    ; split a -> ah (xmm4), al (xmm5)
    mulsd xmm4, [dbl_split]
    movsd xmm2, xmm4
    subsd xmm2, xmm1
    subsd xmm4, xmm2
    movsd xmm5, xmm1
    subsd xmm5, xmm4
    movsd xmm6, xmm3                    ; split b -> bh (xmm6), bl (xmm7)
    mulsd xmm6, [dbl_split]
    movsd xmm2, xmm6
    subsd xmm2, xmm3
    subsd xmm6, xmm2
    movsd xmm7, xmm3
    subsd xmm7, xmm6
    ; err = ((ah*bh - p) + ah*bl + al*bh) + al*bl
    movsd xmm2, xmm4
    mulsd xmm2, xmm6
    subsd xmm2, xmm0
    mulsd xmm4, xmm7                    ; ah*bl
    addsd xmm2, xmm4
    movsd xmm4, xmm5
    mulsd xmm4, xmm6                    ; al*bh
    addsd xmm2, xmm4
    mulsd xmm5, xmm7                    ; al*bl
    addsd xmm2, xmm5
    movsd xmm0, xmm2
    ret
