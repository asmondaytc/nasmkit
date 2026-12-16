; sha256sum.asm - print SHA-256 checksums, like coreutils sha256sum
;   sha256sum [FILE]...     no FILE, or '-': standard input
; Output: 64 hex digits, two spaces, the name ("HASH  FILE"). A name with
; a backslash or newline is written escaped (\\ and \n) and the line then
; starts with '\', as coreutils does. A file that cannot be read is
; reported on stderr ("sha256sum: NAME: No such file or directory"); the
; others are still done and the exit status is 1.
; Shows: hash.inc - sha256_file, sha256_fd (stdin), hex_encode; and the
; SHA-NI instructions when the CPU has them (NK_NO_SHANI=1: plain code).

%include "hash.inc"
%include "fmt.inc"
%include "args.inc"
%include "str.inc"

section .bss
digest: resb SHA256_LEN
hex:    resb SHA256_HEX_LEN + 1
status: resq 1                          ; exit status: 1 if any file failed

section .text
global _start
_start:
    args_init
    cmp qword [nk_argc], 1
    ja .files
    mov rdi, stdin_name                 ; no arguments: standard input
    call sum_one
    quit qword [status]
.files:
    mov r12d, 1                         ; argv index
.next:
    cmp r12, [nk_argc]
    jae .done
    arg r12
    mov rdi, rax
    call sum_one
    inc r12
    jmp .next
.done:
    quit qword [status]

section .rodata
stdin_name: db "-", 0
section .text

; sum_one(name) - print the line for one file ("-" = stdin)
proc sum_one, name
    uses rbx
    mov rbx, [name]
    str_eq rbx, "-"
    .if rax
        sha256_fd STDIN, digest
    .else
        sha256_file rbx, digest
    .endif
    .if rax != 0                        ; -errno: report it, go on
        push rax
        push rax
        eprint "sha256sum: %s: ", rbx
        pop rax
        pop rax
        eprint_errno
        eprint "\n"
        mov qword [status], 1
        return
    .endif
    hex_encode hex, digest, SHA256_LEN
    call needs_escape
    .if rax
        print "\\%s  ", hex
        call print_escaped
    .else
        print "%s  %s", hex, rbx
    .endif
    print "\n"
endproc

; needs_escape - rax = 1 if the name in rbx has a backslash or a newline
needs_escape:
    mov rsi, rbx
    xor eax, eax
.loop:
    mov cl, [rsi]
    test cl, cl
    jz .ret
    inc rsi
    cmp cl, '\'
    je .yes
    cmp cl, 10
    jne .loop
.yes:
    mov eax, 1
.ret:
    ret

; print_escaped - print the name in rbx with \ as \\ and newline as \n
print_escaped:
    push r12
    push r12
    mov r12, rbx
.loop:
    movzx eax, byte [r12]
    test eax, eax
    jz .ret
    inc r12
    .if eax == '\'
        print "\\\\"
    .elseif eax == 10
        print "\\n"
    .else
        print "%c", rax
    .endif
    jmp .loop
.ret:
    pop r12
    pop r12
    ret
