; =============================================================================
;  lib/sort.asm - sorting a Vec                                      (nasmkit)
; =============================================================================
;  void nk_vec_sort(Vec *v, cmp)          STABLE: equal items keep their order
;  void nk_vec_sort_unstable(Vec *v, cmp) in place, no memory needed
;  cmp(a, b) gets the ADDRESSES of two items and returns rax < 0, 0, > 0
;  (C calling convention; called with the stack 16-byte aligned).
;
;  nk_vec_sort sorts an array of pointers to the items (8 bytes each, so
;  big items are not copied around): insertion sort on runs of 16, then
;  bottom-up merging, taking the left item on ties. Then it puts the items
;  themselves in that order in one pass, following the permutation's
;  cycles, so each item is moved about once. Its scratch memory (16 bytes
;  per item, plus one item) is kept for the next sort: repeated sorts do not
;  touch fresh memory again. A sort started from inside a comparison uses a
;  private scratch block instead.
;
;  nk_vec_sort_unstable is an introsort, like C's qsort and C++'s std::sort:
;  quicksort with a median-of-three pivot and Hoare partitioning (fast with
;  many equal keys), insertion sort for ranges of up to 16, and heapsort if
;  the quicksort goes more than 2*log2(n) levels deep, so the time stays
;  O(n log n) on any input. It swaps the items in place and allocates
;  nothing; equal items may change their order.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "vec.inc"
%include "proc.inc"

%define RUN 16

section .bss
sort_buf:  resq 1                       ; the scratch block kept between sorts
sort_cap:  resq 1                       ; its size in bytes
sort_busy: resq 1                       ; 1 while a sort uses it

section .data
; a test hook: the depth at which the introsort switches to heapsort
; (-1: 2*log2(n), the normal choice); tests set it to 0 to sort with
; heapsort only, or small to mix the two
global nk_sort_max_depth
nk_sort_max_depth: dq -1

section .text
global nk_vec_sort, nk_vec_sort_unstable
extern nk_mem_alloc, nk_mem_free, nk_oom

; get_scratch(bytes) -> rax = block, rdx = 1 if it is private (free it after)
proc get_scratch, bytes
    mov eax, 1
    xchg [sort_busy], rax               ; claim the kept block (atomically:
    .if rax == 0                        ; another thread may be sorting too)
        mov rax, [bytes]
        .if rax u> qword [sort_cap]
            mov rdi, [sort_buf]
            .if rdi != 0
                call nk_mem_free
            .endif
            mov rdi, [bytes]
            mov rax, rdi
            shr rax, 1
            add rdi, rax                ; 1.5 times: room to grow
            mov [sort_cap], rdi
            call nk_mem_alloc
            .if rax == 0
                mov qword [sort_cap], 0
                mov qword [sort_buf], 0
                jmp nk_oom
            .endif
            mov [sort_buf], rax
        .endif
        mov rax, [sort_buf]
        xor edx, edx
        return
    .endif
    mov rdi, [bytes]                    ; busy (a sort inside a comparison,
                                        ; or another thread): a private block
    call nk_mem_alloc
    .if rax == 0
        jmp nk_oom
    .endif
    mov edx, 1
endproc

; ---- the frame both sorts use ------------------------------------------------------
; Hand-written, not proc: the stack is aligned once at the start, so the
; comparison is called directly (call [fn]) without re-aligning for every
; one of the n*log2(n) calls, and the loop variables stay in registers.
%define F_FN     [rbp - 48]             ; the comparison
%define F_V      [rbp - 56]
%define F_N      [rbp - 64]
%define F_ES     [rbp - 72]
%define F_DATA   [rbp - 80]
%define F_SRC    [rbp - 88]
%define F_DST    [rbp - 96]
%define F_BUF    [rbp - 104]
%define F_PRIV   [rbp - 112]
%define F_TMP    [rbp - 120]
%define F_WIDTH  [rbp - 128]
%define F_LO     [rbp - 136]
%define F_MID    [rbp - 144]
%define F_HI     [rbp - 152]
%define F_DEPTH  [rbp - 160]
%define F_STACK  (rbp - 168)            ; top of the range stack (grows down)
%define F_LOCALS (168 + 64 * 24)        ; ... room for 64 ranges

%macro frame_enter 0
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, F_LOCALS
    and rsp, -16                        ; aligned for the calls to the comparison
%endmacro
%macro frame_leave 0
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
%endmacro

; ---- the stable sort ---------------------------------------------------------------

nk_vec_sort:
    frame_enter
    mov F_V, rdi
    mov F_FN, rsi
    mov rcx, [rdi + Vec.len]
    mov F_N, rcx
    cmp rcx, 2
    jl .done
    mov rcx, [rdi + Vec.esize]
    mov F_ES, rcx
    test rcx, rcx
    jz .done
    mov rcx, [rdi + Vec.data]
    mov F_DATA, rcx
    ; scratch: two pointer arrays and one item
    mov rdi, F_N
    shl rdi, 4
    add rdi, F_ES
    call get_scratch
    mov F_BUF, rax
    mov F_PRIV, rdx
    mov F_SRC, rax
    mov rcx, F_N
    lea rdx, [rax + rcx*8]
    mov F_DST, rdx
    shl rcx, 4
    add rcx, rax
    mov F_TMP, rcx
    ; the pointers
    mov rbx, F_SRC
    mov rax, F_DATA
    mov rdx, F_ES
    xor ecx, ecx
.ptrs:
    mov [rbx + rcx*8], rax
    add rax, rdx
    inc rcx
    cmp rcx, F_N
    jb .ptrs
    ; insertion sort on runs of RUN: r15 = lo, r12 = i, r13 = j, r14 = x
    xor r15d, r15d
.run:
    lea rax, [r15 + RUN]
    cmp rax, F_N
    jbe .run_hi
    mov rax, F_N
.run_hi:
    mov F_HI, rax
    lea r12, [r15 + 1]
.ins_i:
    cmp r12, F_HI
    jae .run_next
    mov r14, [rbx + r12*8]
    mov r13, r12
.ins_j:
    cmp r13, r15
    jbe .ins_put
    mov rdi, [rbx + r13*8 - 8]
    mov rsi, r14
    call F_FN
    test rax, rax
    jle .ins_put                        ; stable: stop at an equal item
    mov rax, [rbx + r13*8 - 8]
    mov [rbx + r13*8], rax
    dec r13
    jmp .ins_j
.ins_put:
    mov [rbx + r13*8], r14
    inc r12
    jmp .ins_i
.run_next:
    add r15, RUN
    cmp r15, F_N
    jb .run
    ; merging: r15 = lo, r12 = i (left run), r13 = j (right run), r14 = output
    mov qword F_WIDTH, RUN
.pass:
    mov rax, F_WIDTH
    cmp rax, F_N
    jae .merged
    mov rbx, F_SRC
    xor r15d, r15d
.pair:
    cmp r15, F_N
    jae .pass_done
    mov rax, r15
    add rax, F_WIDTH
    cmp rax, F_N
    jbe .pair_mid
    mov rax, F_N
.pair_mid:
    mov F_MID, rax
    add rax, F_WIDTH
    cmp rax, F_N
    jbe .pair_hi
    mov rax, F_N
.pair_hi:
    mov F_HI, rax
    mov r12, r15
    mov r13, F_MID
    mov r14, F_DST
    lea r14, [r14 + r15*8]
.merge:
    cmp r12, F_MID
    jae .take_j_check
    cmp r13, F_HI
    jae .take_i
    mov rdi, [rbx + r13*8]
    mov rsi, [rbx + r12*8]
    call F_FN
    test rax, rax
    js .take_j                          ; right smaller: take it; equal: left
.take_i:
    mov rax, [rbx + r12*8]
    inc r12
    jmp .put
.take_j_check:
    cmp r13, F_HI
    jae .pair_next
.take_j:
    mov rax, [rbx + r13*8]
    inc r13
.put:
    mov [r14], rax
    add r14, 8
    jmp .merge
.pair_next:
    mov rax, F_WIDTH
    lea r15, [r15 + rax*2]
    jmp .pair
.pass_done:
    mov rax, F_SRC                      ; the result is now in dst
    mov rcx, F_DST
    mov F_SRC, rcx
    mov F_DST, rax
    shl qword F_WIDTH, 1
    jmp .pass
.merged:
    ; pointers -> item numbers: idx[k] = the item that belongs at place k
    mov rbx, F_SRC
    mov r12, F_ES
    xor ecx, ecx
.idx:
    mov rax, [rbx + rcx*8]
    sub rax, F_DATA
    xor edx, edx
    div r12
    mov [rbx + rcx*8], rax
    inc rcx
    cmp rcx, F_N
    jb .idx
    ; put the items in place, one permutation cycle at a time
    xor r13d, r13d                      ; i
.cycle:
    cmp [rbx + r13*8], r13
    je .cycle_next
    mov rsi, r13                        ; tmp = item i
    imul rsi, r12
    add rsi, F_DATA
    mov rdi, F_TMP
    mov rcx, r12
    rep movsb
    mov r14, r13                        ; j
.follow:
    mov r15, [rbx + r14*8]              ; k: the item that belongs at j
    mov [rbx + r14*8], r14              ; j is done
    mov rdi, r14
    imul rdi, r12
    add rdi, F_DATA
    cmp r15, r13
    je .close                           ; back at the start: it is in tmp
    mov rsi, r15
    imul rsi, r12
    add rsi, F_DATA
    mov rcx, r12
    rep movsb
    mov r14, r15
    jmp .follow
.close:
    mov rsi, F_TMP
    mov rcx, r12
    rep movsb
.cycle_next:
    inc r13
    cmp r13, F_N
    jb .cycle
    ; give the scratch block back
    cmp qword F_PRIV, 0
    je .release
    mov rdi, F_BUF
    call nk_mem_free
    jmp .done
.release:
    mov qword [sort_busy], 0
.done:
    frame_leave

; ---- the in-place sort (introsort) -----------------------------------------------
; rbx = data, r12 = esize; ranges lo..hi (inclusive) on a stack in the frame

; addr REG, INDEX -> REG = data + INDEX * esize
%macro addr 2
    mov %1, %2
    imul %1, r12
    add %1, rbx
%endmacro

; compare items I and J (indexes): rax = cmp(item I, item J)
%macro cmp_items 2
    addr rdi, %1
    addr rsi, %2
    call F_FN
%endmacro

; swap items I and J (indexes); clobbers rax, rcx, rdx, rsi, rdi
%macro swap_items 2
    addr rsi, %1
    addr rdi, %2
    cmp r12, 8                          ; 8-byte items (numbers, pointers):
    jne %%general                       ; swap them right here
    mov rax, [rsi]
    mov rdx, [rdi]
    mov [rsi], rdx
    mov [rdi], rax
    jmp %%done
%%general:
    call swap_mem
%%done:
%endmacro

; swap_mem: exchange r12 bytes at rsi and rdi (8 at a time, then bytes)
swap_mem:
    mov rcx, r12
    cmp rsi, rdi
    je .done
.q:
    cmp rcx, 8
    jb .b
    mov rax, [rsi]
    mov rdx, [rdi]
    mov [rsi], rdx
    mov [rdi], rax
    add rsi, 8
    add rdi, 8
    sub rcx, 8
    jmp .q
.b:
    test rcx, rcx
    jz .done
    mov al, [rsi]
    mov dl, [rdi]
    mov [rsi], dl
    mov [rdi], al
    inc rsi
    inc rdi
    dec rcx
    jmp .b
.done:
    ret

nk_vec_sort_unstable:
    frame_enter
    mov F_FN, rsi
    mov rcx, [rdi + Vec.len]
    cmp rcx, 2
    jl .done
    mov r12, [rdi + Vec.esize]
    test r12, r12
    jz .done
    mov rbx, [rdi + Vec.data]
    ; depth limit 2 * floor(log2(n)) (or the test hook)
    bsr rdx, rcx
    shl rdx, 1
    mov rax, [nk_sort_max_depth]
    test rax, rax
    js .depth_ok
    mov rdx, rax
.depth_ok:
    ; the range stack: [F_STACK - k*24] = lo, hi, depth; r15 = entries
    lea rax, [F_STACK]
    mov qword [rax], 0
    lea rcx, [rcx - 1]
    mov [rax - 8], rcx
    mov [rax - 16], rdx
    mov r15d, 1
.next_range:
    test r15, r15
    jz .done
    dec r15
    imul rax, r15, 24
    neg rax
    lea rax, [F_STACK + rax]
    mov rcx, [rax]
    mov F_LO, rcx
    mov rcx, [rax - 8]
    mov F_HI, rcx
    mov rcx, [rax - 16]
    mov F_DEPTH, rcx
.range:
    mov rax, F_HI
    sub rax, F_LO
    cmp rax, RUN
    jl .insertion
    cmp qword F_DEPTH, 0
    je .heapsort
    dec qword F_DEPTH
    ; --- median of three to lo
    mov r13, F_HI
    sub r13, F_LO
    shr r13, 1
    add r13, F_LO                       ; mid
    cmp_items r13, F_LO
    test rax, rax
    jns .m1
    swap_items r13, F_LO
.m1:
    cmp_items F_HI, F_LO
    test rax, rax
    jns .m2
    swap_items F_HI, F_LO
.m2:
    cmp_items F_HI, r13
    test rax, rax
    jns .m3
    swap_items F_HI, r13
.m3:
    swap_items F_LO, r13
    ; --- Hoare: r13 = i, r14 = j; the pivot stays at lo
    mov r13, F_LO
    mov r14, F_HI
    inc r14
.scan_i:
    inc r13
    cmp r13, F_HI
    jg .scan_j
    cmp_items r13, F_LO
    test rax, rax
    js .scan_i
.scan_j:
    dec r14
    cmp_items r14, F_LO
    test rax, rax
    jg .scan_j
    cmp r13, r14
    jge .placed
    swap_items r13, r14
    jmp .scan_i
.placed:
    swap_items F_LO, r14                ; the pivot at r14
    ; push the larger side, go on with the smaller one
    mov rax, r14
    sub rax, F_LO                       ; left size
    mov rcx, F_HI
    sub rcx, r14                        ; right size
    imul rdx, r15, 24
    neg rdx
    lea rdx, [F_STACK + rdx]
    inc r15
    mov rsi, F_DEPTH
    mov [rdx - 16], rsi
    cmp rax, rcx
    jl .left_smaller
    mov rsi, F_LO                       ; push left, continue right
    mov [rdx], rsi
    lea rsi, [r14 - 1]
    mov [rdx - 8], rsi
    lea rsi, [r14 + 1]
    mov F_LO, rsi
    jmp .range
.left_smaller:
    lea rsi, [r14 + 1]                  ; push right, continue left
    mov [rdx], rsi
    mov rsi, F_HI
    mov [rdx - 8], rsi
    lea rsi, [r14 - 1]
    mov F_HI, rsi
    jmp .range
    ; --- small ranges: insertion sort by adjacent swaps
.insertion:
    mov r13, F_LO
.ins_i:
    inc r13
    cmp r13, F_HI
    jg .next_range
    mov r14, r13
.ins_j:
    cmp r14, F_LO
    jle .ins_i
    lea rax, [r14 - 1]
    mov F_MID, rax
    cmp_items F_MID, r14
    test rax, rax
    jle .ins_i
    swap_items F_MID, r14
    dec r14
    jmp .ins_j
    ; --- too deep: heapsort the range (r13 = count, r14 = root, r15 saved)
.heapsort:
    mov F_MID, r15                      ; keep the stack count
    mov r15, F_HI
    sub r15, F_LO
    inc r15                             ; count
    mov r13, r15
    shr r13, 1                          ; build: roots count/2-1 .. 0
.build:
    test r13, r13
    jz .extract
    dec r13
    mov r14, r13
    call .sift
    jmp .build
.extract:
    cmp r15, 1
    jle .heap_done
    dec r15
    mov rax, F_LO
    add rax, r15
    mov F_DEPTH, rax
    swap_items F_LO, F_DEPTH
    xor r14d, r14d
    call .sift
    jmp .extract
.heap_done:
    mov r15, F_MID
    jmp .next_range
    ; sift down from root r14 in a heap of r15 items starting at lo; the
    ; call misaligns the stack by 8: re-align around the comparisons
.sift:
    sub rsp, 8
.sift_loop:
    lea rax, [r14*2 + 1]                ; first child
    cmp rax, r15
    jge .sift_done
    mov F_WIDTH, rax                    ; child
    lea rcx, [rax + 1]
    cmp rcx, r15
    jge .sift_cmp
    mov rax, F_LO
    add rax, F_WIDTH
    lea rcx, [rax + 1]
    mov F_TMP, rcx
    cmp_items rax, F_TMP
    test rax, rax
    jns .sift_cmp
    inc qword F_WIDTH                   ; the bigger child
.sift_cmp:
    mov rax, F_LO
    add rax, r14
    mov F_SRC, rax                      ; root (absolute)
    mov rcx, F_LO
    add rcx, F_WIDTH
    mov F_DST, rcx                      ; child (absolute)
    cmp_items F_SRC, F_DST
    test rax, rax
    jns .sift_done
    swap_items F_SRC, F_DST
    mov r14, F_WIDTH
    jmp .sift_loop
.sift_done:
    add rsp, 8
    ret
.done:
    frame_leave
