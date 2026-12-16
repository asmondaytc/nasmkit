; wc.asm - count lines, words and bytes, like wc(1). No libc.
;   wc [FILE]...     with no FILE, reads stdin; prints a total for 2+ files
; Shows: the buffered line reader from file.inc on files and stdin.

%include "io.inc"
%include "file.inc"

section .bss
rd:      resb NkReader_size
lines:   resq 1                 ; counts for the current input
words:   resq 1
bytes:   resq 1
t_lines: resq 1                 ; totals
t_words: resq 1
t_bytes: resq 1
status:  resq 1

section .text
global _start

_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv
    cmp r12, 1
    ja .files
    mov edi, STDIN
    call count_fd
    xor edi, edi                ; no name
    call report
    sys_exit 0

.files:
    mov r14, 1
.next:
    cmp r14, r12
    jae .totals
    mov r15, [r13 + r14*8]
    sys_open r15, O_RDONLY
    jerr .open_failed
    mov rbx, rax
    mov rdi, rbx
    call count_fd
    sys_close rbx
    mov rdi, r15
    call report
    mov rax, [lines]
    add [t_lines], rax
    mov rax, [words]
    add [t_words], rax
    mov rax, [bytes]
    add [t_bytes], rax
    jmp .advance
.open_failed:
    push rax
    eprint_lit "wc: "
    eprint_cstr r15
    eprint_lit ": "
    pop rax
    eprint_errno
    eprint_lit 10
    mov qword [status], 1
.advance:
    inc r14
    jmp .next

.totals:
    cmp r12, 3                  ; at least two files named
    jb .exit
    mov rax, [t_lines]
    mov [lines], rax
    mov rax, [t_words]
    mov [words], rax
    mov rax, [t_bytes]
    mov [bytes], rax
    lea rdi, [total_name]
    call report
.exit:
    sys_exit qword [status]

section .rodata
total_name: db "total", 0
section .text

; -----------------------------------------------------------------------------
; count_fd(fd) - fill lines/words/bytes for everything readable from fd
; -----------------------------------------------------------------------------
count_fd:
    push rbx
    push r12
    xor eax, eax
    mov [lines], rax
    mov [words], rax
    mov [bytes], rax
    mov rsi, rdi
    lea rdi, [rd]
    call nk_reader_init
.line:
    read_line rd
    test rax, rax
    jz .done
    js .error
    add [lines], rcx            ; rcx = 1 when the line had a newline
    add [bytes], rdx
    add [bytes], rcx
    ; words: count starts of runs of non-blank characters
    mov rbx, rax                ; rbx = cursor
    lea r12, [rax + rdx]        ; r12 = end
    xor ecx, ecx                ; rcx = 1 while inside a word
.char:
    cmp rbx, r12
    jae .line
    movzx eax, byte [rbx]
    inc rbx
    cmp al, ' '
    je .blank
    cmp al, 9                   ; tab
    je .blank
    cmp al, 11                  ; vertical tab, form feed, CR
    jb .not_blank
    cmp al, 13
    jbe .blank
.not_blank:
    test ecx, ecx
    jnz .char
    mov ecx, 1
    inc qword [words]
    jmp .char
.blank:
    xor ecx, ecx
    jmp .char
.error:
    die "wc: read"
.done:
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; report(name or 0) - " lines words bytes name"
; -----------------------------------------------------------------------------
report:
    push rbx
    mov rbx, rdi
    print_udec qword [lines]
    print_lit " "
    print_udec qword [words]
    print_lit " "
    print_udec qword [bytes]
    test rbx, rbx
    jz .nl
    print_lit " "
    print_cstr rbx
.nl:
    print_nl
    pop rbx
    ret
