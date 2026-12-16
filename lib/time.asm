; =============================================================================
;  lib/time.asm - clocks, sleeping and date formatting for time.inc (nasmkit)
; =============================================================================
;  nk_time_now()            rax = seconds since 1970-01-01 UTC, rdx = nanoseconds
;  nk_time_mono()           rax = nanoseconds on a clock that never jumps
;                           (for measuring durations)
;  nk_sleep_ms(ms)          sleep (restarts after signals); rax = 0
;  nk_time_format(buf, size, seconds) -> rax = length;
;                           "YYYY-MM-DD HH:MM:SS" in UTC (seconds >= 0)
;  nk_time_split(seconds, Tm*)  fill a Tm struct (UTC): year, month (1-12),
;                           day, hour, minute, second, weekday (0 = Sunday),
;                           yearday (0-365)
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "time.inc"

extern nk_vsprint

section .rodata
datefmt: db "%04d-%02d-%02d %02d:%02d:%02d", 0

section .text
global nk_time_now, nk_time_mono, nk_sleep_ms, nk_time_format, nk_time_split

nk_time_now:
    sub rsp, 24
    mov edi, CLOCK_REALTIME
    mov rsi, rsp
    mov eax, SYS_clock_gettime
    syscall
    mov rax, [rsp]
    mov rdx, [rsp + 8]
    add rsp, 24
    ret

nk_time_mono:
    sub rsp, 24
    mov edi, CLOCK_MONOTONIC
    mov rsi, rsp
    mov eax, SYS_clock_gettime
    syscall
    mov rax, [rsp]
    imul rax, rax, 1000000000
    add rax, [rsp + 8]
    add rsp, 24
    ret

nk_sleep_ms:
    sub rsp, 24
    mov rax, rdi
    xor edx, edx
    mov ecx, 1000
    div rcx
    mov [rsp], rax                      ; seconds
    imul rdx, rdx, 1000000
    mov [rsp + 8], rdx                  ; nanoseconds
.again:
    mov rdi, rsp
    mov rsi, rsp                        ; remaining time written back
    mov eax, SYS_nanosleep
    syscall
    cmp rax, -EINTR
    je .again
    xor eax, eax
    add rsp, 24
    ret

; civil date from days since 1970-01-01 (Howard Hinnant's algorithm)
nk_time_split:
    push rbx
    mov rbx, rsi                        ; Tm*
    ; before 1970: move forward by whole 400-year cycles (which repeat the
    ; calendar and the weekdays exactly) so the unsigned math below works,
    ; then take the cycles off the era again
    xor ecx, ecx
    test rdi, rdi
    jns .shifted
    mov rax, rdi
    neg rax
    xor edx, edx
    mov rcx, 146097 * 86400
    div rcx
    lea rcx, [rax + 1]                  ; cycles
    mov rax, 146097 * 86400
    imul rax, rcx
    add rdi, rax
.shifted:
    push rcx
    mov rax, rdi
    xor edx, edx
    mov ecx, 86400
    div rcx                             ; rax = days, rdx = second of the day
    mov r8, rax                         ; days
    mov rax, rdx
    xor edx, edx
    mov ecx, 3600
    div rcx
    mov [rbx + Tm.hour], rax
    mov rax, rdx
    xor edx, edx
    mov ecx, 60
    div rcx
    mov [rbx + Tm.minute], rax
    mov [rbx + Tm.second], rdx
    ; weekday: 1970-01-01 was a Thursday (4)
    lea rax, [r8 + 4]
    xor edx, edx
    mov ecx, 7
    div rcx
    mov [rbx + Tm.weekday], rdx
    ; z = days + 719468; era = z / 146097; doe = z - era * 146097
    lea rax, [r8 + 719468]
    xor edx, edx
    mov ecx, 146097
    div rcx                             ; rax = era, rdx = doe
    mov r9, rax                         ; era
    sub r9, [rsp]                       ; minus the cycles added
    mov r10, rdx                        ; doe
    ; yoe = (doe - doe/1460 + doe/36524 - doe/146096) / 365
    mov r11, r10
    mov rax, r10
    xor edx, edx
    mov ecx, 1460
    div rcx
    sub r11, rax
    mov rax, r10
    xor edx, edx
    mov ecx, 36524
    div rcx
    add r11, rax
    mov rax, r10
    xor edx, edx
    mov ecx, 146096
    div rcx
    sub r11, rax
    mov rax, r11
    xor edx, edx
    mov ecx, 365
    div rcx
    mov r11, rax                        ; yoe
    ; doy = doe - (365*yoe + yoe/4 - yoe/100)
    imul rax, r11, 365
    mov rcx, r11
    shr rcx, 2
    add rax, rcx
    push rax
    mov rax, r11
    xor edx, edx
    mov ecx, 100
    div rcx
    mov rcx, rax
    pop rax
    sub rax, rcx
    mov rdx, r10
    sub rdx, rax                        ; doy (from March 1)
    ; mp = (5*doy + 2) / 153; day = doy - (153*mp + 2)/5 + 1
    push rdx
    lea rax, [rdx + rdx*4 + 2]
    xor edx, edx
    mov ecx, 153
    div rcx
    mov rsi, rax                        ; mp
    imul rax, rsi, 153
    add rax, 2
    xor edx, edx
    mov ecx, 5
    div rcx
    pop rdx
    sub rdx, rax
    inc rdx
    mov [rbx + Tm.day], rdx
    ; month = mp < 10 ? mp + 3 : mp - 9
    lea rax, [rsi + 3]
    cmp rsi, 10
    jb .month
    lea rax, [rsi - 9]
.month:
    mov [rbx + Tm.month], rax
    ; year = yoe + era*400 + (month <= 2)
    imul rcx, r9, 400
    add rcx, r11
    cmp rax, 2
    ja .year
    inc rcx
.year:
    mov [rbx + Tm.year], rcx
    ; yearday: days since Jan 1 of that year
    mov rax, [rbx + Tm.month]
    ; cumulative days before each month (non-leap), then +1 after Feb in leap years
    lea rdx, [cumdays]
    mov rax, [rdx + rax*8 - 8]
    add rax, [rbx + Tm.day]
    dec rax
    cmp qword [rbx + Tm.month], 2
    jbe .yd
    ; leap: year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
    mov r8, rax
    mov rax, rcx
    test al, 3
    jnz .noleap
    xor edx, edx
    mov r10d, 100
    div r10
    test rdx, rdx
    jnz .leap
    mov rax, rcx
    xor edx, edx
    mov r10d, 400
    div r10
    test rdx, rdx
    jnz .noleap
.leap:
    inc r8
.noleap:
    mov rax, r8
.yd:
    mov [rbx + Tm.yearday], rax
    add rsp, 8                          ; the cycle count
    pop rbx
    ret

nk_time_format:
    push rbx
    push r12
    push r13
    sub rsp, Tm_size + 8
    mov r12, rdi                        ; buf
    mov r13, rsi                        ; size
    mov rdi, rdx
    mov rsi, rsp
    call nk_time_split
    ; args for "%04d-%02d-%02d %02d:%02d:%02d"
    sub rsp, 48
    mov rax, [rsp + 48 + Tm.year]
    mov [rsp], rax
    mov rax, [rsp + 48 + Tm.month]
    mov [rsp + 8], rax
    mov rax, [rsp + 48 + Tm.day]
    mov [rsp + 16], rax
    mov rax, [rsp + 48 + Tm.hour]
    mov [rsp + 24], rax
    mov rax, [rsp + 48 + Tm.minute]
    mov [rsp + 32], rax
    mov rax, [rsp + 48 + Tm.second]
    mov [rsp + 40], rax
    mov rdi, r12
    mov rsi, r13
    lea rdx, [datefmt]
    mov rcx, rsp
    mov r8d, 6
    call nk_vsprint
    add rsp, 48 + Tm_size + 8
    pop r13
    pop r12
    pop rbx
    ret

section .rodata
align 8
cumdays: dq 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334
