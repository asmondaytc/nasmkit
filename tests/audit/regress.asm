; regress.asm - one check for each bug found in the December 2026 audit
%include "fmt.inc"
%include "heap.inc"
%include "map.inc"
%include "vec.inc"
%include "time.inc"
%include "term_ansi.inc"
section .data
count: dq 7                     ; same names as proc arguments below
ab:    dq 8
dst:   dq 10
section .bss
m:     resb Map_size
v:     resb Vec_size
tbuf:  resb 32
small: resb 8
canary: resb 8
key:   resq 1
section .text
global _start
proc f1, count, c               ; "count" must be released at endproc
    mov rax, [count]
endproc
proc f2, ab, b
    local d, dst
    mov rax, [ab]
endproc
%macro expect 3                 ; name, value, expected
    mov rax, %2
    mov rbx, %3
    .if rax != rbx
        eprint "FAIL %s: got %d, expected %d\n", %1, rax, rbx
        inc r15
    .else
        print "ok   %s\n", %1
    .endif
%endmacro
_start:
    xor r15d, r15d
    invoke f1, 1, 2
    invoke f2, 3, 4
    expect "proc argument names released", qword [count], 7
    expect "proc local names released", qword [ab], 8
    expect "proc local 'dst' released", qword [dst], 10
    ; map: add/delete churn must not grow the table
    map_init m
    xor r12d, r12d
    .while r12 < 100000
        mov [key], r12                  ; 8-byte binary key
        map_setn m, key, 8, 1
        map_deln m, key, 8
        inc r12
    .endw
    expect "map stays small under set/del churn", qword [m + Map.cap], 16
    ; heap: impossible sizes fail
    mem_alloc -1
    expect "mem_alloc(2^64-1) returns 0", rax, 0
    mem_alloc -15
    expect "mem_alloc(2^64-15) returns 0", rax, 0
    ; vec of zero-size items
    vec_init v, 0
    xor r12d, r12d
    .while r12 < 20
        vec_add v
        inc r12
    .endw
    expect "vec with element size 0", qword [v + Vec.len], 20
    ; time before 1970
    time_format tbuf, 32, -1
    str_eq tbuf, "1969-12-31 23:59:59"
    expect "time_format(-1)", rax, 1
    time_format tbuf, 32, -86400 * 365
    str_eq tbuf, "1969-01-01 00:00:00"
    expect "time_format(-365 days)", rax, 1
    ; term_read_line with no room
    mov rax, 0x21215952414e4143          ; "CANARY!!"
    mov [canary], rax
    term_read_line small, 0
    expect "term_read_line size 0 returns -1", rax, -1
    mov rax, 0x21215952414e4143
    expect "term_read_line size 0 writes nothing", qword [canary], rax
    ; big-block quarantine: many more frees than the ring holds still work,
    ; and a freed block's memory really goes back (mappings stay bounded)
    xor r12d, r12d
    .while r12 < 10000
        mem_alloc 70000
        .if rax == 0
            eprint "FAIL big alloc %d returned 0\n", r12
            inc r15
            .break
        .endif
        mov byte [rax + 69999], 1
        mem_free rax
        inc r12
    .endw
    expect "10000 big alloc/free cycles", r12, 10000
    .if r15 != 0
        sys_exit 1
    .endif
    sys_exit 0
