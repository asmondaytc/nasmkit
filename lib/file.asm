; =============================================================================
;  lib/file.asm - whole-file and line-at-a-time helpers for file.inc (nasmkit)
; =============================================================================
;  System V ABI: args rdi, rsi, rdx; results rax (+ rdx); rbx, rbp, r12-r15
;  preserved. Only system calls: works with or without libc.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "file.inc"

%define SYS_mremap      25
%define MREMAP_MAYMOVE  1
%define HDR             16      ; header before file data: [capacity, unused]

section .text
global nk_read_file, nk_free_file, nk_write_file, nk_next_line
global nk_reader_init, nk_read_line

; -----------------------------------------------------------------------------
; nk_read_file(path) -> rax = data (NUL-terminated) or -errno, rdx = size
;   Works for regular files and for files that report size 0 (/proc, pipes).
;   The buffer is private and writable; release it with nk_free_file.
; -----------------------------------------------------------------------------
nk_read_file:
    push rbx                    ; fd
    push r12                    ; mapping base
    push r13                    ; capacity (bytes, including header)
    push r14                    ; bytes read so far
    push r15
    sub rsp, STAT_SIZE

    mov esi, O_RDONLY
    mov eax, SYS_open
    syscall
    test rax, rax
    js .ret
    mov rbx, rax

    mov rdi, rbx
    mov rsi, rsp
    mov eax, SYS_fstat
    syscall
    test rax, rax
    js .fail_close

    ; capacity = header + size + 1 (NUL), at least one page, page-rounded
    mov r13, [rsp + st_size]
    add r13, HDR + 1 + 4095
    and r13, -4096
    xor edi, edi
    mov rsi, r13
    mov edx, PROT_READ | PROT_WRITE
    mov r10d, MAP_PRIVATE | MAP_ANONYMOUS
    mov r8, -1
    xor r9d, r9d
    mov eax, SYS_mmap
    syscall
    test rax, rax
    js .fail_close
    mov r12, rax
    xor r14d, r14d

.read:
    ; room left = capacity - header - used - 1 (keep space for the NUL)
    mov rdx, r13
    sub rdx, HDR + 1
    sub rdx, r14
    jnz .have_room
    ; full: double the mapping
    mov rdi, r12
    mov rsi, r13
    lea rdx, [r13 * 2]
    mov r10d, MREMAP_MAYMOVE
    mov eax, SYS_mremap
    syscall
    test rax, rax
    js .fail_unmap
    mov r12, rax
    shl r13, 1
    jmp .read
.have_room:
    mov rdi, rbx
    lea rsi, [r12 + HDR + r14]
    mov eax, SYS_read
    syscall
    test rax, rax
    js .fail_unmap
    jz .done
    add r14, rax
    jmp .read

.done:
    mov rdi, rbx
    mov eax, SYS_close
    syscall
    mov [r12], r13              ; header: capacity for nk_free_file
    mov byte [r12 + HDR + r14], 0
    lea rax, [r12 + HDR]
    mov rdx, r14
    jmp .ret

.fail_unmap:
    mov r15, rax
    mov rdi, r12
    mov rsi, r13
    mov eax, SYS_munmap
    syscall
    mov rax, r15
.fail_close:
    mov r15, rax
    mov rdi, rbx
    mov eax, SYS_close
    syscall
    mov rax, r15
.ret:
    add rsp, STAT_SIZE
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_free_file(data) - release a buffer from nk_read_file
; -----------------------------------------------------------------------------
nk_free_file:
    sub rdi, HDR
    mov rsi, [rdi]
    mov eax, SYS_munmap
    syscall
    ret

; -----------------------------------------------------------------------------
; nk_write_file(path, buf, len) -> rax = 0 or -errno
;   Creates or truncates the file (mode 0644) and writes all of buf.
; -----------------------------------------------------------------------------
nk_write_file:
    push rbx
    push r12
    push r13
    mov r12, rsi                ; next byte
    mov r13, rdx                ; bytes left
    mov esi, O_WRONLY | O_CREAT | O_TRUNC
    mov edx, 0644o
    mov eax, SYS_open
    syscall
    test rax, rax
    js .ret
    mov rbx, rax
.write:
    test r13, r13
    jz .close
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov eax, SYS_write
    syscall
    test rax, rax
    js .fail
    add r12, rax
    sub r13, rax
    jmp .write
.close:
    mov rdi, rbx
    mov eax, SYS_close
    syscall                     ; close errors are reported too
    jmp .ret
.fail:
    mov r12, rax
    mov rdi, rbx
    mov eax, SYS_close
    syscall
    mov rax, r12
.ret:
    pop r13
    pop r12
    pop rbx
    ret

; -----------------------------------------------------------------------------
; nk_next_line(cursor*) -> rax = line start or 0 at end, rdx = length
;   cursor* points to a qword holding the current position in a
;   NUL-terminated buffer; it is advanced past the line and its newline.
;   The newline is not included in the length; rcx = 1 if the line ended
;   with a newline, 0 if it was the unterminated last line.
; -----------------------------------------------------------------------------
nk_next_line:
    mov rax, [rdi]
    cmp byte [rax], 0
    je .end
    mov rsi, rax
.scan:
    mov cl, [rsi]
    test cl, cl
    jz .last
    cmp cl, 10
    je .newline
    inc rsi
    jmp .scan
.newline:
    mov rdx, rsi
    sub rdx, rax
    inc rsi
    mov [rdi], rsi
    mov ecx, 1
    ret
.last:                          ; final line without a trailing newline
    mov rdx, rsi
    sub rdx, rax
    mov [rdi], rsi
    xor ecx, ecx
    ret
.end:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    ret

; -----------------------------------------------------------------------------
; nk_reader_init(reader*, fd) - set up a buffered line reader (NkReader)
; -----------------------------------------------------------------------------
nk_reader_init:
    mov [rdi + NkReader.fd], rsi
    xor eax, eax
    mov [rdi + NkReader.pos], rax
    mov [rdi + NkReader.len], rax
    mov [rdi + NkReader.eof], rax
    ret

; -----------------------------------------------------------------------------
; nk_read_line(reader*) -> rax = line start, rdx = length (no newline)
;                          rcx = 1 if a newline ended the line, else 0
;                          rax = 0 at end of input, rax = -errno on error
;   The line lives in the reader's buffer until the next call. A line
;   longer than NK_READER_BUFSZ comes back in buffer-sized pieces.
; -----------------------------------------------------------------------------
nk_read_line:
    push rbx
    mov rbx, rdi
.scan:
    mov rcx, [rbx + NkReader.len]
    mov rdx, [rbx + NkReader.pos]
    sub rcx, rdx                        ; unread bytes
    lea rsi, [rbx + NkReader.buf + rdx] ; first unread byte
    mov rdi, rsi
    mov al, 10
    test rcx, rcx
    jz .not_found
    repne scasb
    jne .not_found
    ; rdi = one past the newline
    lea rdx, [rdi - 1]
    sub rdx, rsi                        ; length
    lea rax, [rbx + NkReader.buf]
    sub rdi, rax
    mov [rbx + NkReader.pos], rdi
    mov rax, rsi
    mov ecx, 1
    pop rbx
    ret

.not_found:
    mov rcx, [rbx + NkReader.len]
    sub rcx, [rbx + NkReader.pos]       ; unread bytes
    cmp qword [rbx + NkReader.eof], 0
    jne .at_eof
    ; slide unread bytes to the front of the buffer
    mov rdx, [rbx + NkReader.pos]
    lea rsi, [rbx + NkReader.buf + rdx]
    lea rdi, [rbx + NkReader.buf]
    mov [rbx + NkReader.len], rcx
    mov qword [rbx + NkReader.pos], 0
    rep movsb
    mov rdx, [rbx + NkReader.len]
    cmp rdx, NK_READER_BUFSZ
    je .whole_buffer                    ; line too long: hand back a piece
    ; refill
    mov rdi, [rbx + NkReader.fd]
    lea rsi, [rbx + NkReader.buf + rdx]
    neg rdx
    add rdx, NK_READER_BUFSZ
    xor eax, eax                        ; SYS_read
    syscall
    test rax, rax
    js .ret
    jnz .got
    mov qword [rbx + NkReader.eof], 1
    jmp .scan
.got:
    add [rbx + NkReader.len], rax
    jmp .scan

.at_eof:
    test rcx, rcx
    jz .end
.whole_buffer:                          ; return all unread bytes as a line
    mov rdx, [rbx + NkReader.len]
    mov rcx, [rbx + NkReader.pos]
    lea rax, [rbx + NkReader.buf + rcx]
    sub rdx, rcx
    mov rcx, [rbx + NkReader.len]
    mov [rbx + NkReader.pos], rcx
    xor ecx, ecx
    pop rbx
    ret
.end:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
.ret:
    pop rbx
    ret
