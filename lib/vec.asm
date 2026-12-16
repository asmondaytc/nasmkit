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
;  void  nk_vec_sort(Vec *v, cmp)            stable sort; cmp(a*, b*) -> <0, 0, >0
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
global nk_vec_remove, nk_vec_clear, nk_vec_free, nk_oom, nk_vec_sort
extern nk_mem_realloc, nk_mem_free, nk_mem_set, nk_mem_copy, nk_exit, nk_mem_alloc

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

; -----------------------------------------------------------------------------
; nk_vec_sort(Vec *v, long (*cmp)(void *a, void *b))
;   Sorts the items in place, stable (equal items keep their order): a
;   bottom-up merge sort, O(n log n) compares, with a temporary copy of the
;   items from nk_mem_alloc. cmp gets the ADDRESSES of two items and returns
;   a negative number, 0 or a positive number (a < b, equal, a > b), in the C
;   calling convention: a proc or a C function both work; it is called with
;   the stack 16-byte aligned. Out of memory stops the program like vec_add.
; -----------------------------------------------------------------------------
%define VS_V      [rbp - 48]
%define VS_CMP    [rbp - 56]
%define VS_N      [rbp - 64]
%define VS_ES     [rbp - 72]
%define VS_SRC    [rbp - 80]
%define VS_DST    [rbp - 88]
%define VS_TMP    [rbp - 96]
%define VS_WIDTH  [rbp - 104]
%define VS_LO     [rbp - 112]
%define VS_MID    [rbp - 120]
%define VS_HI     [rbp - 128]
nk_vec_sort:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88
    and rsp, -16                        ; callers' alignment is not known
    mov VS_V, rdi
    mov VS_CMP, rsi
    mov rax, [rdi + Vec.len]
    mov VS_N, rax
    cmp rax, 2
    jb .done
    mov rcx, [rdi + Vec.esize]
    mov VS_ES, rcx
    test rcx, rcx
    jz .done                            ; zero-size items: nothing to move
    imul rdi, rax, 1
    imul rdi, rcx
    call nk_mem_alloc
    test rax, rax
    jz nk_oom
    mov VS_TMP, rax
    mov VS_DST, rax
    mov rax, VS_V
    mov rax, [rax + Vec.data]
    mov VS_SRC, rax
    mov qword VS_WIDTH, 1
.pass:
    mov rax, VS_WIDTH
    cmp rax, VS_N
    jae .passes_done
    mov qword VS_LO, 0
.run:
    mov rax, VS_LO
    cmp rax, VS_N
    jae .run_done
    ; mid = min(lo + width, n), hi = min(lo + 2*width, n)
    mov rcx, VS_N
    mov rdx, VS_WIDTH
    lea rax, [rax + rdx]
    cmp rax, rcx
    cmova rax, rcx
    mov VS_MID, rax
    add rax, rdx
    cmp rax, rcx
    cmova rax, rcx
    mov VS_HI, rax
    ; merge src[lo, mid) and src[mid, hi) into dst[lo, hi)
    mov r12, VS_LO                      ; i
    mov r13, VS_MID                     ; j
    mov r14, VS_LO                      ; k
    mov r15, VS_ES
.merge:
    cmp r12, VS_MID
    jae .take_j
    cmp r13, VS_HI
    jae .take_i
    ; cmp(src + j*es, src + i*es) < 0 ? take j : take i  (ties: i, stable)
    mov rdi, r13
    imul rdi, r15
    add rdi, VS_SRC
    mov rsi, r12
    imul rsi, r15
    add rsi, VS_SRC
    call VS_CMP
    test rax, rax
    js .take_j
.take_i:
    cmp r12, VS_MID
    jae .merged
    mov rsi, r12
    inc r12
    jmp .copy
.take_j:
    cmp r13, VS_HI
    jae .merged
    mov rsi, r13
    inc r13
.copy:
    imul rsi, r15
    add rsi, VS_SRC
    mov rdi, r14
    imul rdi, r15
    add rdi, VS_DST
    inc r14
    cmp r15, 8
    jne .copy_any
    mov rax, [rsi]                      ; the common case: 8-byte items
    mov [rdi], rax
    jmp .merge
.copy_any:
    mov rdx, r15
    call nk_mem_copy
    jmp .merge
.merged:
    mov rax, VS_HI
    mov VS_LO, rax
    jmp .run
.run_done:
    mov rax, VS_SRC                     ; the merged runs are now in dst
    mov rcx, VS_DST
    mov VS_SRC, rcx
    mov VS_DST, rax
    shl qword VS_WIDTH, 1
    jmp .pass
.passes_done:
    mov rax, VS_V
    mov rdi, [rax + Vec.data]
    cmp rdi, VS_SRC
    je .free
    mov rsi, VS_SRC                     ; the result is in the copy
    mov rdx, VS_N
    imul rdx, VS_ES
    call nk_mem_copy
.free:
    mov rdi, VS_TMP
    call nk_mem_free
.done:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
