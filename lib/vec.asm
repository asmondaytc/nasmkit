; =============================================================================
;  lib/vec.asm - growable arrays for vec.inc                         (nasmkit)
; =============================================================================
;  struct Vec { void *data; long len; long cap; long esize; }   (32 bytes)
;
;  void  nk_vec_init(Vec *v, long esize)     empty vector of esize-byte items
;  void *nk_vec_add(Vec *v)                  append a zeroed item, -> its address
;  void *nk_vec_push(Vec *v, long value)     append value (its low esize bytes,
;                                            up to 8), -> the item's address
;  void *nk_vec_at(Vec *v, long i)           address of item i, or 0 if i >= len
;  void *nk_vec_pop(Vec *v)                  remove the last item, -> its address
;                                            (valid until the next add), 0 if empty
;  void  nk_vec_remove(Vec *v, long i)       delete item i, shifting the rest down
;  void  nk_vec_clear(Vec *v)                len = 0 (memory kept)
;  void  nk_vec_free(Vec *v)                 release the memory, len = cap = 0
;  (sorting: lib/sort.asm)
;
;  Growing doubles the capacity (starting at 8 items). Out of memory stops
;  the program with a message (exit status 1).
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "vec.inc"

section .rodata
msg_oom: db "nasmkit: out of memory (vec)", 10
msg_oom_len equ $ - msg_oom

section .text
global nk_vec_init, nk_vec_add, nk_vec_push, nk_vec_at, nk_vec_pop
global nk_vec_remove, nk_vec_clear, nk_vec_free, nk_oom
extern nk_mem_realloc, nk_mem_free, nk_mem_set, nk_mem_copy, nk_exit

nk_vec_init:
    xor eax, eax
    mov [rdi + Vec.data], rax
    mov [rdi + Vec.len], rax
    mov [rdi + Vec.cap], rax
    mov [rdi + Vec.esize], rsi
    ret

; nk_oom: shared "out of memory" exit for the collections
nk_oom:
    mov edi, STDERR
    lea rsi, [msg_oom]
    mov edx, msg_oom_len
    mov eax, SYS_write
    syscall
    mov edi, 1
    jmp nk_exit

; make room for one more item (rbx = v); clobbers caller-saved registers
grow:
    mov rax, [rbx + Vec.len]
    cmp rax, [rbx + Vec.cap]
    jb .done
    mov rsi, [rbx + Vec.cap]
    shl rsi, 1
    jnz .sized
    mov esi, 8
.sized:
    mov [rbx + Vec.cap], rsi
    cmp qword [rbx + Vec.esize], 0
    je .done                            ; zero-size items take no memory
    imul rsi, [rbx + Vec.esize]
    jo nk_oom                           ; capacity * size overflows
    mov rdi, [rbx + Vec.data]
    call nk_mem_realloc
    test rax, rax
    jz nk_oom
    mov [rbx + Vec.data], rax
.done:
    ret

nk_vec_add:
    push rbx
    mov rbx, rdi
    call grow
    mov rdi, [rbx + Vec.len]
    imul rdi, [rbx + Vec.esize]
    add rdi, [rbx + Vec.data]
    inc qword [rbx + Vec.len]
    push rdi
    xor esi, esi
    mov rdx, [rbx + Vec.esize]
    call nk_mem_set
    pop rax
    pop rbx
    ret

nk_vec_push:
    push rbx
    push r12
    mov rbx, rdi
    mov r12, rsi                        ; value
    mov rdi, rbx
    call nk_vec_add                     ; rax = new zeroed item
    mov rcx, [rbx + Vec.esize]
    cmp rcx, 8
    jbe .small
    mov ecx, 8
.small:
    mov rdx, r12                        ; store the low esize bytes
    xor esi, esi
.byte:
    cmp rsi, rcx
    jae .done
    mov [rax + rsi], dl
    shr rdx, 8
    inc rsi
    jmp .byte
.done:
    pop r12
    pop rbx
    ret

nk_vec_at:
    cmp rsi, [rdi + Vec.len]
    jae .none                           ; unsigned: negative i is out of range
    mov rax, rsi
    imul rax, [rdi + Vec.esize]
    add rax, [rdi + Vec.data]
    ret
.none:
    xor eax, eax
    ret

nk_vec_pop:
    mov rax, [rdi + Vec.len]
    test rax, rax
    jz .empty
    dec rax
    mov [rdi + Vec.len], rax
    imul rax, [rdi + Vec.esize]
    add rax, [rdi + Vec.data]
    ret
.empty:
    xor eax, eax
    ret

nk_vec_remove:
    cmp rsi, [rdi + Vec.len]
    jae .done
    push rbx
    mov rbx, rdi
    mov rcx, [rbx + Vec.esize]
    mov rdi, rsi
    imul rdi, rcx
    add rdi, [rbx + Vec.data]           ; item i
    lea rsi, [rdi + rcx]                ; item i+1
    mov rdx, [rbx + Vec.len]
    dec rdx
    imul rdx, rcx
    add rdx, [rbx + Vec.data]
    sub rdx, rdi                        ; bytes after item i
    call nk_mem_copy
    dec qword [rbx + Vec.len]
    pop rbx
.done:
    ret

nk_vec_clear:
    mov qword [rdi + Vec.len], 0
    ret

nk_vec_free:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + Vec.data]
    call nk_mem_free
    xor eax, eax
    mov [rbx + Vec.data], rax
    mov [rbx + Vec.len], rax
    mov [rbx + Vec.cap], rax
    pop rbx
    ret
