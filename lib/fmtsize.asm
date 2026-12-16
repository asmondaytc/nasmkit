; =============================================================================
;  lib/fmtsize.asm - sizes for people: "4.5 KiB" (fmt_size, buf_size) (nasmkit)
; =============================================================================
;  long nk_fmt_size(char *buf, unsigned long bytes)
;      write the size as text into buf (at least FMT_SIZE_MAX = 16 bytes),
;      NUL-terminated; rax = its length (without the NUL, at most 10)
;  void nk_buf_size(NkBuf *b, unsigned long bytes)
;      append the same text to a growable buffer (buf.inc)
;
;  The text:
;    below 1024        "0 B" ... "1023 B"
;    from 1024         one decimal and a binary unit: "1.0 KiB", "4.5 KiB",
;                      "293.0 KiB", "1023.9 KiB", "1.0 MiB" ... "16.0 EiB"
;  The unit is the largest of KiB, MiB, GiB, TiB, PiB, EiB that is not
;  larger than the size; the tenths are rounded to the nearest (a half
;  rounds up). A size that rounds to 1024.0 of its unit is shown as 1.0 of
;  the next one (1048575 bytes is "1.0 MiB", not "1024.0 KiB").
;
;  System V ABI; only rax, rcx, rdx, rsi, rdi, r8-r11 change. No libc.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "buf.inc"

section .rodata
units: db "KiB", 0, "MiB", 0, "GiB", 0, "TiB", 0, "PiB", 0, "EiB", 0

section .text
global nk_fmt_size, nk_buf_size
extern nk_utoa, nk_buf_reserve, nk_buf_commit

nk_fmt_size:
    mov r8, rdi                         ; the start, for the length
    cmp rsi, 1024
    jae .big
    mov rax, rsi
    call nk_utoa                        ; rdi = after the digits
    mov byte [rdi], ' '
    mov byte [rdi + 1], 'B'
    mov byte [rdi + 2], 0
    lea rax, [rdi + 2]
    sub rax, r8      ; nklint: ok (nk_utoa keeps r8-r11)
    ret
.big:
    mov r9, rsi                         ; the size
    mov ecx, 10                         ; log2 of the unit: KiB
    xor r10d, r10d                      ; unit index: 0 = KiB ... 5 = EiB
.unit:
    cmp r10d, 5
    je .found
    mov rax, r9
    add ecx, 10
    shr rax, cl                         ; size / next unit
    sub ecx, 10
    test rax, rax
    jz .found                           ; smaller than the next unit
    add ecx, 10
    inc r10d
    jmp .unit
.found:
    mov r11d, 1
    shl r11, cl                         ; the unit in bytes
    ; tenths = (size * 10 + unit / 2) / unit, with a 128-bit product
    mov rax, r9
    mov edx, 10
    mul rdx
    mov rsi, r11
    shr rsi, 1
    add rax, rsi
    adc rdx, 0
    div r11
    cmp rax, 10240                      ; rounded up to 1024.0 of the unit:
    jb .print
    inc r10d                            ; 1.0 of the next one
    mov eax, 10
.print:
    xor edx, edx
    mov ecx, 10
    div rcx                             ; rax = whole units, rdx = tenths
    mov r9, rdx
    call nk_utoa
    mov byte [rdi], '.'
    lea eax, [r9 + '0']   ; nklint: ok (nk_utoa keeps r8-r11)
    mov [rdi + 1], al
    mov byte [rdi + 2], ' '
    lea rsi, [units]
    mov eax, [rsi + r10*4]              ; "KiB" and its NUL   ; nklint: ok (nk_utoa keeps r8-r11)
    mov [rdi + 3], eax
    lea rax, [rdi + 6]
    sub rax, r8   ; nklint: ok (nk_utoa keeps r8-r11)
    ret

nk_buf_size:
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi                        ; the NkBuf
    mov r12, rsi                        ; the size
    mov esi, 16                         ; FMT_SIZE_MAX: room for the text
    call nk_buf_reserve
    mov rdi, rax
    mov rsi, r12
    call nk_fmt_size
    mov rdi, rbx
    mov rsi, rax
    call nk_buf_commit                  ; the NUL stays outside len
    add rsp, 8
    pop r12
    pop rbx
    ret
