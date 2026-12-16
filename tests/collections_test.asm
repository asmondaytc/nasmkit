; collections_test.asm - heap.inc, vec.inc, map.inc; compared with collections_test.expected
%include "proc.inc"
%include "fmt.inc"
%include "heap.inc"
%include "vec.inc"
%include "map.inc"
%include "str.inc"

section .bss
v:      resb Vec_size
m:      resb Map_size
iter:   resq 1
keybuf: resb 32

section .text
global _start
_start:
    ; ---- heap: classes, reuse, big blocks, realloc keeps contents
    mem_alloc 10
    mov rbx, rax
    mem_size rbx
    mov rcx, rbx
    and rcx, 15
    print "alloc 10 -> size %d, address mod 16 = %d\n", rax, rcx
    mem_free rbx
    mem_alloc 12                  ; a freed block waits before reuse
    cmp rax, rbx                  ; (compare before print overwrites rax)
    sete al
    movzx eax, al
    print "freed block reused at once: %d\n", rax
    mem_alloc 100000
    mov rbx, rax
    mem_set rbx, 'A', 100000
    mem_realloc rbx, 5000000
    mov rbx, rax
    movzx eax, byte [rbx + 99999]
    mem_size rbx
    mov r12, rax
    movzx eax, byte [rbx + 99999]
    print "big realloc keeps data: %c, size >= 5000000: %d\n", rax, r12
    mem_free rbx
    mem_alloc 20                  ; small -> grows through classes
    mov rbx, rax
    str_copy rbx, keybuf, 1
    mov dword [rbx], 'abc'
    mem_realloc rbx, 3000         ; small to big
    mov rbx, rax
    print "small->big keeps data: %s\n", rbx
    mem_free rbx
    mem_alloc_zero 64
    mov rbx, rax
    xor ecx, ecx
    xor edx, edx
.zsum:
    add dl, [rbx + rcx]
    inc ecx
    cmp ecx, 64
    jb .zsum
    print "alloc_zero sum %d\n", rdx

    ; ---- vec: 100000 pushes, at, pop, remove
    vec_init v, 8
    xor ebx, ebx
.push:
    vec_push v, rbx
    inc rbx
    cmp rbx, 100000
    jb .push
    vec_at v, 99999
    mov rbx, [rax]
    vec_at v, 100000
    print "vec len %d last %d out-of-range %d\n", qword [v + Vec.len], rbx, rax
    vec_remove v, 0
    vec_at v, 0
    mov rbx, [rax]
    vec_pop v
    mov rcx, [rax]
    print "after remove first=%d popped=%d len=%d\n", rbx, rcx, qword [v + Vec.len]
    vec_free v

    ; ---- map: word counts with keys given as ptr+len
    map_init m
    xor ebx, ebx
.ins:
    mov rax, rbx
    xor edx, edx
    mov ecx, 1000
    div rcx                        ; key = rbx mod 1000 -> 1000 distinct keys
    sprint keybuf, 32, "key%d", rdx
    mov r12, rax                   ; length
    map_slotn m, keybuf, r12
    inc qword [rax]
    inc rbx
    cmp rbx, 20000
    jb .ins
    map_get m, k_seven
    print "count=%d key7=%d found=%d\n", qword [m + Map.count], rax, rdx
    map_get m, k_missing
    print "missing -> %d found=%d\n", rax, rdx
    map_del m, k_seven
    mov rbx, rax
    map_get m, k_seven
    print "del -> %d, then found=%d count=%d\n", rbx, rdx, qword [m + Map.count]
    map_set m, k_seven, 777
    map_get m, k_seven
    print "re-set -> %d\n", rax
    ; sum all values by iterating
    mov qword [iter], 0
    xor ebx, ebx
    xor r12d, r12d
.walk:
    map_next m, iter
    test rax, rax
    jz .walked
    add rbx, rdx
    inc r12
    jmp .walk
.walked:
    print "walk: %d entries, values sum %d\n", r12, rbx
    map_free m
    print "count after free %d\n", qword [m + Map.count]
    sys_exit 0

section .rodata
k_seven:   db "key7", 0
k_missing: db "nope", 0
