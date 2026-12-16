; cat.asm - concatenate files to stdout, like cat(1). No libc.
;   cat [FILE]...     with no FILE, copies stdin
; Shows: argv access in _start, open/read/write/close, partial writes,
; errno reporting, and continuing after an error like the real cat.

%include "io.inc"

%define BUFSZ 65536

section .bss
buf:    resb BUFSZ
status: resq 1                  ; exit status: 1 if any file failed

section .text
global _start

_start:
    mov r12, [rsp]              ; argc
    lea r13, [rsp + 8]          ; argv
    cmp r12, 1
    ja .files
    xor edi, edi                ; no arguments: stdin
    call copy_fd
    sys_exit 0

.files:
    mov r14, 1                  ; argv index
.next:
    cmp r14, r12
    jae .done
    mov r15, [r13 + r14*8]      ; path
    sys_open r15, O_RDONLY
    jerr .open_failed
    mov rbx, rax
    mov rdi, rbx
    call copy_fd
    sys_close rbx
    jmp .advance
.open_failed:
    push rax
    eprint_lit "cat: "
    eprint_cstr r15
    eprint_lit ": "
    pop rax
    eprint_errno
    eprint_lit 10
    mov qword [status], 1
.advance:
    inc r14
    jmp .next
.done:
    sys_exit qword [status]

; -----------------------------------------------------------------------------
; copy_fd(fd) - copy everything from fd to stdout
; -----------------------------------------------------------------------------
copy_fd:
    push rbx
    push r12
    push r13
    mov rbx, rdi                ; rbx = input fd
.read:
    sys_read rbx, buf, BUFSZ
    or_die "cat: read"
    test rax, rax
    jz .eof
    lea r13, [buf]              ; r13 = next byte to write
    mov r12, rax                ; r12 = bytes left
.write:                         ; write() may write less than asked: loop
    sys_write STDOUT, r13, r12
    or_die "cat: write"
    add r13, rax
    sub r12, rax
    jnz .write
    jmp .read
.eof:
    pop r13
    pop r12
    pop rbx
    ret
