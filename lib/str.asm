; =============================================================================
;  lib/str.asm - strings, memory blocks, number parsing for str.inc   (nasmkit)
; =============================================================================
;  System V ABI: args rdi, rsi, rdx; results rax (+ rdx); rbx, rbp, r12-r15
;  preserved. No system calls, no libc.  Strings are NUL-terminated bytes.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"

section .text
global nk_str_eq, nk_str_cmp, nk_str_copy, nk_str_cat, nk_str_find
global nk_str_chr, nk_str_starts, nk_str_ends, nk_str_upper, nk_str_lower
global nk_str_trim, nk_next_token, nk_mem_copy, nk_mem_set, nk_mem_eq
global nk_parse_sdec, nk_parse_hex
extern nk_strlen                        ; lib/io.asm

; -----------------------------------------------------------------------------
; nk_str_cmp(a, b) -> rax < 0, 0, > 0  (bytes compared as unsigned, like strcmp)
; -----------------------------------------------------------------------------
nk_str_cmp:
.loop:
    movzx eax, byte [rdi]
    movzx ecx, byte [rsi]
    sub eax, ecx
    jnz .done
    test ecx, ecx
    jz .done
    inc rdi
    inc rsi
    jmp .loop
.done:
    movsxd rax, eax
    ret

; nk_str_eq(a, b) -> rax = 1 if equal, else 0
nk_str_eq:
    call nk_str_cmp
    test rax, rax
    sete al
    movzx eax, al
    ret

; -----------------------------------------------------------------------------
; nk_str_copy(dst, src, size) -> rax = strlen(src)
;   Copies at most size-1 bytes and always NUL-terminates (if size > 0).
;   rax >= size means the copy was cut short. (Like BSD strlcpy.)
; -----------------------------------------------------------------------------
nk_str_copy:
    push rdi
    mov rax, rsi
    xor ecx, ecx                        ; bytes copied
    test rdx, rdx
    jz .count
.copy:
    lea r8, [rdx - 1]
    cmp rcx, r8
    jae .terminate
    mov r9b, [rsi + rcx]
    test r9b, r9b
    jz .terminate
    mov [rdi + rcx], r9b
    inc rcx
    jmp .copy
.terminate:
    mov byte [rdi + rcx], 0
.count:
    mov rdi, rsi
    call nk_strlen                      ; rax = full length of src
    pop rdi
    ret

; -----------------------------------------------------------------------------
; nk_str_cat(dst, src, size) -> rax = length the result would have
;   Appends src to the string in dst, never writing past size bytes in all;
;   always NUL-terminated (if dst had a NUL within size). (Like strlcat.)
; -----------------------------------------------------------------------------
nk_str_cat:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi
    xor ecx, ecx                        ; length of dst, at most size
.dlen:
    cmp rcx, rdx
    jae .full
    cmp byte [rdi + rcx], 0
    je .append
    inc rcx
    jmp .dlen
.full:                                  ; no NUL in dst within size
    mov rdi, r12
    call nk_strlen
    add rax, rdx
    jmp .ret
.append:
    lea rdi, [rbx + rcx]
    mov rsi, r12
    push rcx
    sub rdx, rcx
    call nk_str_copy                    ; rax = strlen(src)
    pop rcx
    add rax, rcx
.ret:
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_str_chr(s, c) -> rax = pointer to the first byte c in s, or 0
;   (c = 0 finds the terminating NUL)
;   SSE2, 16 bytes per step, page-safe like nk_strlen (lib/io.asm): only
;   aligned 16-byte blocks are read, so nothing past the page that holds the
;   NUL is touched. Each block is compared twice, with c and with 0; the
;   first hit of either decides. xmm0-xmm3 are saved in the red zone.
; -----------------------------------------------------------------------------
nk_str_chr:
    movdqu [rsp - 16], xmm0
    movdqu [rsp - 32], xmm1
    movdqu [rsp - 48], xmm2
    movdqu [rsp - 64], xmm3
    movzx esi, sil
    imul esi, esi, 0x01010101           ; c in all four bytes
    movd xmm2, esi
    pshufd xmm2, xmm2, 0                ; c in all 16 bytes
    pxor xmm0, xmm0                     ; 16 zero bytes
    mov rax, rdi
    and rax, -16                        ; the aligned block holding s[0]
    mov ecx, edi
    and ecx, 15                         ; bytes of that block before s
    movdqa xmm1, [rax]
    movdqa xmm3, xmm1
    pcmpeqb xmm1, xmm0                  ; 0xFF at a NUL
    pcmpeqb xmm3, xmm2                  ; 0xFF at a c
    por xmm1, xmm3
    pmovmskb edx, xmm1
    shr edx, cl                         ; forget the bytes before s
    test edx, edx
    jz .scan
    bsf edx, edx
    add rdx, rdi                        ; address of the first NUL or c
    jmp .hit
.scan:
    add rax, 16
    movdqa xmm1, [rax]
    movdqa xmm3, xmm1
    pcmpeqb xmm1, xmm0
    pcmpeqb xmm3, xmm2
    por xmm1, xmm3
    pmovmskb edx, xmm1
    test edx, edx
    jz .scan
    bsf edx, edx
    add rdx, rax
.hit:
    xor eax, eax
    cmp [rdx], sil                      ; c (also when c = 0) or the NUL?
    cmove rax, rdx
    movdqu xmm0, [rsp - 16]
    movdqu xmm1, [rsp - 32]
    movdqu xmm2, [rsp - 48]
    movdqu xmm3, [rsp - 64]
    ret

; -----------------------------------------------------------------------------
; nk_str_find(haystack, needle) -> rax = pointer to the first match, or 0
;   (an empty needle matches at the start)
; -----------------------------------------------------------------------------
nk_str_find:
    mov rax, rdi
.start:
    xor ecx, ecx
.cmp:
    mov dl, [rsi + rcx]
    test dl, dl
    jz .found                           ; whole needle matched
    cmp dl, [rax + rcx]
    jne .next
    inc rcx
    jmp .cmp
.next:
    cmp byte [rax], 0
    je .none
    inc rax
    jmp .start
.none:
    xor eax, eax
.found:
    ret

; nk_str_starts(s, prefix) -> rax = 1 if s begins with prefix
nk_str_starts:
.loop:
    mov al, [rsi]
    test al, al
    jz .yes
    cmp al, [rdi]
    jne .no
    inc rdi
    inc rsi
    jmp .loop
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; nk_str_ends(s, suffix) -> rax = 1 if s ends with suffix
nk_str_ends:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    call nk_strlen
    mov r13, rax                        ; len(s)
    mov rdi, r12
    call nk_strlen                      ; len(suffix)
    cmp rax, r13
    ja .no
    mov rdi, rbx
    add rdi, r13
    sub rdi, rax                        ; s + len(s) - len(suffix)
    mov rsi, r12
    call nk_str_cmp
    test rax, rax
    jnz .no
    mov eax, 1
    jmp .ret
.no:
    xor eax, eax
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; nk_str_upper(s) / nk_str_lower(s): ASCII case change in place; rax = s
nk_str_upper:
    mov rax, rdi
.loop:
    mov cl, [rdi]
    test cl, cl
    jz .done
    lea edx, [rcx - 'a']
    cmp dl, 25
    ja .next
    sub cl, 32
    mov [rdi], cl
.next:
    inc rdi
    jmp .loop
.done:
    ret

nk_str_lower:
    mov rax, rdi
.loop:
    mov cl, [rdi]
    test cl, cl
    jz .done
    lea edx, [rcx - 'A']
    cmp dl, 25
    ja .next
    add cl, 32
    mov [rdi], cl
.next:
    inc rdi
    jmp .loop
.done:
    ret

; is_space: ZF=1 if al is space, tab, newline, CR, VT or FF
is_space:
    cmp al, ' '
    je .yes
    cmp al, 9
    jb .no
    cmp al, 13
    ja .no
    cmp al, al                          ; ZF = 1
.yes:
    ret
.no:
    test esp, esp                       ; ZF = 0 (rsp is never 0)
    ret

; -----------------------------------------------------------------------------
; nk_str_trim(s) -> rax = first non-blank byte, rdx = length without
;   leading/trailing blanks (space, tab, CR, LF, VT, FF). s is not changed.
; -----------------------------------------------------------------------------
nk_str_trim:
.lead:
    mov al, [rdi]
    test al, al
    jz .empty
    call is_space
    jne .body
    inc rdi
    jmp .lead
.body:
    push rdi
    call nk_strlen
    pop rdi
    lea rcx, [rdi + rax]                ; one past the end
.trail:
    mov al, [rcx - 1]
    call is_space
    jne .done
    dec rcx
    jmp .trail
.done:
    mov rax, rdi
    mov rdx, rcx
    sub rdx, rdi
    ret
.empty:
    mov rax, rdi
    xor edx, edx
    ret

; -----------------------------------------------------------------------------
; nk_next_token(cursor*, delims) -> rax = token start (0 when none left),
;   rdx = token length. *cursor is a pointer into a NUL-terminated string;
;   leading delimiters are skipped, and *cursor is left after the token.
;   The string is not modified.
; -----------------------------------------------------------------------------
nk_next_token:
    push rbx
    push r12
    mov rbx, rdi                        ; cursor*
    mov r12, rsi                        ; delims
    mov rdi, [rbx]
.skip:                                  ; skip delimiters
    mov al, [rdi]
    test al, al
    jz .none
    call .is_delim
    jne .token
    inc rdi
    jmp .skip
.token:
    mov r8, rdi                         ; start
.scan:
    mov al, [rdi]
    test al, al
    jz .end
    call .is_delim
    je .end
    inc rdi
    jmp .scan
.end:
    mov [rbx], rdi
    mov rax, r8
    mov rdx, rdi
    sub rdx, r8
    jmp .ret
.none:
    mov [rbx], rdi
    xor eax, eax
    xor edx, edx
.ret:
    pop r12
    pop rbx
    ret
.is_delim:                              ; ZF=1 if al is in delims (r12)
    mov rsi, r12
.d:
    mov cl, [rsi]
    test cl, cl
    jz .not
    cmp cl, al
    je .yes
    inc rsi
    jmp .d
.not:
    test esp, esp                       ; ZF = 0
.yes:
    ret

; -----------------------------------------------------------------------------
; nk_mem_copy(dst, src, n) -> rax = dst. Overlapping blocks are handled
;   (memmove semantics).
; -----------------------------------------------------------------------------
nk_mem_copy:
    mov rax, rdi
    mov rcx, rdx
    cmp rdi, rsi
    je .done
    jb .forward
    lea r8, [rsi + rdx]
    cmp rdi, r8
    jae .forward                        ; no overlap
    ; dst overlaps the end of src: copy backwards
    lea rsi, [rsi + rdx - 1]
    lea rdi, [rdi + rdx - 1]
    std
    rep movsb
    cld
    ret
.forward:
    rep movsb
.done:
    ret

; nk_mem_set(dst, byte, n) -> rax = dst
nk_mem_set:
    mov r8, rdi
    mov eax, esi
    mov rcx, rdx
    rep stosb
    mov rax, r8
    ret

; nk_mem_eq(a, b, n) -> rax = 1 if the n bytes are equal (also for n = 0)
;   SSE2: 16 bytes of each block per step with unaligned loads; the last
;   step re-reads the final 16 bytes (overlapping), so no byte outside
;   a[0..n) and b[0..n) is ever read. Under 16 bytes: two overlapping
;   qwords, two dwords, or single bytes. xmm0, xmm1 saved in the red zone.
; -----------------------------------------------------------------------------
nk_mem_eq:
    xor eax, eax
    cmp rdx, 16
    jb .small
    movdqu [rsp - 16], xmm0
    movdqu [rsp - 32], xmm1
    lea r8, [rdi + rdx - 16]            ; the last 16 bytes of a
    lea r9, [rsi + rdx - 16]            ; and of b
.loop:
    movdqu xmm0, [rdi]
    movdqu xmm1, [rsi]
    pcmpeqb xmm0, xmm1                  ; 0xFF where the bytes agree
    pmovmskb ecx, xmm0
    cmp ecx, 0xFFFF
    jne .vdone                          ; a difference
    add rdi, 16
    add rsi, 16
    cmp rdi, r8
    jb .loop                            ; more than 16 bytes left
    movdqu xmm0, [r8]                   ; the last 16 (may overlap)
    movdqu xmm1, [r9]
    pcmpeqb xmm0, xmm1
    pmovmskb ecx, xmm0
    cmp ecx, 0xFFFF
.vdone:
    sete al
    movdqu xmm0, [rsp - 16]
    movdqu xmm1, [rsp - 32]
    ret
.small:                                 ; 0..15 bytes
    cmp edx, 8
    jb .lt8
    mov rcx, [rdi]                      ; 8..15: first and last 8 bytes
    xor rcx, [rsi]
    mov r8, [rdi + rdx - 8]
    xor r8, [rsi + rdx - 8]
    or rcx, r8
    sete al
    ret
.lt8:
    cmp edx, 4
    jb .lt4
    mov ecx, [rdi]                      ; 4..7: first and last 4 bytes
    xor ecx, [rsi]
    mov r8d, [rdi + rdx - 4]
    xor r8d, [rsi + rdx - 4]
    or ecx, r8d
    sete al
    ret
.lt4:                                   ; 0..3: byte by byte
    test edx, edx
    jz .equal
    mov cl, [rdi]
    cmp cl, [rsi]
    jne .ret
    inc rdi
    inc rsi
    dec edx
    jmp .lt4
.equal:
    mov eax, 1
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_parse_sdec(ptr) -> rax = value, rdx = first byte not used
;   Optional leading + or -, then decimal digits. No digits: rax = 0 and
;   rdx = ptr. Overflow wraps (no check).
; -----------------------------------------------------------------------------
nk_parse_sdec:
    mov rdx, rdi
    xor r8d, r8d                        ; negative?
    mov al, [rdx]
    cmp al, '-'
    jne .plus
    mov r8d, 1
    inc rdx
    jmp .digits
.plus:
    cmp al, '+'
    jne .digits
    inc rdx
.digits:
    mov r9, rdx                         ; where digits start
    xor eax, eax
.next:
    movzx ecx, byte [rdx]
    sub ecx, '0'
    cmp ecx, 9
    ja .end
    imul rax, rax, 10
    add rax, rcx
    inc rdx
    jmp .next
.end:
    cmp rdx, r9
    jne .sign
    mov rdx, rdi                        ; no digits at all
    xor eax, eax
    ret
.sign:
    test r8d, r8d
    jz .ret
    neg rax
.ret:
    ret

; -----------------------------------------------------------------------------
; nk_parse_hex(ptr) -> rax = value, rdx = first byte not used
;   Optional 0x/0X prefix, then hex digits (either case). No digits:
;   rax = 0 and rdx = ptr.
; -----------------------------------------------------------------------------
nk_parse_hex:
    mov rdx, rdi
    cmp byte [rdx], '0'
    jne .digits
    mov al, [rdx + 1]
    or al, 0x20                         ; 'X' -> 'x'
    cmp al, 'x'
    jne .digits
    add rdx, 2
.digits:
    mov r9, rdx
    xor eax, eax
.next:
    movzx ecx, byte [rdx]
    lea r8d, [rcx - '0']
    cmp r8d, 9
    jbe .add
    or ecx, 0x20                        ; lower case
    lea r8d, [rcx - 'a']
    cmp r8d, 5
    ja .end
    add r8d, 10
.add:
    shl rax, 4
    or rax, r8
    inc rdx
    jmp .next
.end:
    cmp rdx, r9
    jne .ret
    mov rdx, rdi
    xor eax, eax
.ret:
    ret
