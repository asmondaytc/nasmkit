; regex_test.asm - checks for regex.inc (run by tests/checks/regex.sh)
;   regex_test batch FILE     for each record in FILE (little-endian):
;                               u32 flags, u32 patlen, pattern,
;                               u32 textlen, text, u32 from
;                             print one line:
;                               "E OFFSET MESSAGE" for a bad pattern, else
;                               "S f [s e] X f [caps] F f L f [ls le]"
;                             S: regex_search_from (text, from)
;                             X: regex_exec (text, from): all groups
;                             F: regex_match (the whole text)
;                             L: regex_find_line (the whole text)
;   regex_test time PATTERN N SUFFIX   search N bytes of 'a' and SUFFIX,
;                             print "found F START END ms MS"
;   regex_test threads PATTERN  8 threads search the same handle at once,
;                             10000 times each; "threads ok" or "BAD"
;   regex_test lines PATTERN FILE [vm]   count the lines of FILE that
;                             match (regex_find_line), like grep -c; vm:
;                             without the DFA. Prints "COUNT lines, MS ms"
;   regex_test abi            every routine keeps rbx, rbp, r12-r15, rsp, DF
%include "regex.inc"
%include "fmt.inc"
%include "args.inc"
%include "file.inc"
%include "heap.inc"
%include "time.inc"
%include "thread.inc"

section .bss
caps:      resq 2 * 1002
cbuf:      resq 1
saved_rsp: resq 1
abi_rax:   resq 1
abi_bad:   resq 1
abi_n:     resq 1
th_re:     resq 1
th_bad:    resq 1
th_text:   resb 4096
th_s:      resq 1
th_e:      resq 1

section .text
global _start
_start:
    args_init
    arg 1
    test rax, rax
    jz .usage
    mov rbx, rax
    str_eq rbx, "batch"
    test rax, rax
    jnz batch_mode
    str_eq rbx, "time"
    test rax, rax
    jnz time_mode
    str_eq rbx, "threads"
    test rax, rax
    jnz threads_mode
    str_eq rbx, "abi"
    test rax, rax
    jnz abi_mode
    str_eq rbx, "lines"
    test rax, rax
    jnz lines_mode
.usage:
    fail "usage: regex_test batch FILE | time PATTERN N SUFFIX | threads PATTERN | abi"

; ---------------------------------------------------------------- batch ---
; r12 = cursor, r13 = end of the file, rbx = handle, r14 = text, r15 = len
batch_mode:
    arg 2
    read_file rax
    or_die "read batch file"
    mov r12, rax
    lea r13, [rax + rdx]
.record:
    cmp r12, r13
    jae .done
    mov ebp, [r12 + 4]                  ; pattern length
    lea rdi, [r12 + 8]                  ; the pattern, NUL-terminated
    mov ecx, ebp                        ; in a copy
    push rdi
    push rcx
    lea rdi, [rcx + 1]
    mem_alloc rdi
    pop rcx
    pop rsi
    mov rdi, rax
    mov [cbuf], rax
    rep movsb
    mov byte [rdi], 0
    mov eax, [r12]                      ; flags
    regex_compile qword [cbuf], rax
    push rax
    push rdx
    push rcx
    mem_free qword [cbuf]
    pop rcx
    pop rdx
    pop rax
    lea r12, [r12 + 8 + rbp]
    mov r15d, [r12]                     ; text length
    lea r14, [r12 + 4]
    lea r12, [r14 + r15 + 4]            ; the next record
    mov ebp, [r12 - 4]                  ; from
    test rax, rax
    jnz .compiled
    print "E %d %s\n", rcx, rdx
    jmp .record
.compiled:
    mov rbx, rax
    ; S
    regex_search_from rbx, r14, r15, rbp
    .if rax == 1
        print "S 1 %d %d ", rdx, rcx
    .else
        print "S %d ", rax
    .endif
    ; X
    regex_exec rbx, r14, r15, rbp, caps
    .if rax == 1
        print "X 1"
        regex_groups rbx
        lea rbp, [rax * 2 + 2]
        xor esi, esi
        .while rsi < rbp
            push rsi
            push rsi
            print " %d", qword [caps + rsi * 8]
            pop rsi
            pop rsi
            inc rsi
        .endw
        print " "
    .else
        print "X %d ", rax
    .endif
    ; F (the text with a NUL after it)
    lea rdi, [r15 + 1]
    mem_alloc rdi
    mov [cbuf], rax
    mem_copy rax, r14, r15
    mov rax, [cbuf]
    mov byte [rax + r15], 0
    regex_match rbx, qword [cbuf]
    print "F %d ", rax
    mem_free qword [cbuf]
    ; L
    regex_find_line rbx, r14, r15
    .if rax == 1
        print "L 1 %d %d\n", rdx, rcx
    .else
        print "L %d\n", rax
    .endif
    regex_free rbx
    jmp .record
.done:
    quit 0

; ----------------------------------------------------------------- time ---
time_mode:
    arg 2
    regex_compile rax, 0
    test rax, rax
    jnz .ok
    fail "bad pattern"
.ok:
    mov rbx, rax
    arg 3
    parse_udec rax
    mov r13, rax                        ; N
    arg 4                               ; SUFFIX
    mov rbp, rax
    strlen rbp
    mov r15, rax
    lea rdi, [r13 + r15]
    mem_alloc rdi
    mov r12, rax
    mem_set r12, 'a', r13
    lea rdi, [r12 + r13]
    mem_copy rdi, rbp, r15
    add r13, r15                        ; the text length
    time_mono
    mov r14, rax
    regex_search rbx, r12, r13
    push rdx
    push rcx
    mov r15, rax
    time_mono
    sub rax, r14
    xor edx, edx
    mov ecx, 1000000
    div rcx
    pop rcx
    pop rdx
    print "found %d %d %d ms %d\n", r15, rdx, rcx, rax
    quit 0

; -------------------------------------------------------------- threads ---
; th_text: 4000 bytes of "ab..." with the pattern's match somewhere; every
; thread searches it 10000 times and compares with the first result
threads_mode:
    arg 2
    regex_compile rax, 0
    test rax, rax
    jnz .ok
    fail "bad pattern"
.ok:
    mov [th_re], rax
    xor ecx, ecx
.fill:
    mov eax, ecx
    and eax, 3
    add eax, 'a'
    mov [th_text + rcx], al
    inc ecx
    cmp ecx, 4000
    jb .fill
    mov dword [th_text + 3000], "x12y"
    regex_search qword [th_re], th_text, 4000
    mov [th_s], rdx
    mov [th_e], rcx
    print "match %d %d %d\n", rax, rdx, rcx
    parallel_for 8, th_work, 0, 8
    .if qword [th_bad] == 0
        print "threads ok\n"
    .else
        print "BAD %d\n", qword [th_bad]
    .endif
    quit 0

proc th_work, i, ctx
    uses rbx, r12
    mov ebx, 10000
    .while rbx != 0
        regex_search qword [th_re], th_text, 4000
        .if rax != 1
            atomic_inc th_bad
        .elseif rdx != qword [th_s]
            atomic_inc th_bad
        .elseif rcx != qword [th_e]
            atomic_inc th_bad
        .endif
        regex_find_line qword [th_re], th_text, 4000
        .if rax != 1
            atomic_inc th_bad
        .endif
        dec rbx
    .endw
endproc

; ---------------------------------------------------------------- lines ---
extern nk_regex_use_dfa
lines_mode:
    arg 4
    .if rax != 0
        mov qword [nk_regex_use_dfa], 0
    .endif
    arg 2
    regex_compile rax, 0
    test rax, rax
    jnz .ok
    fail "bad pattern"
.ok:
    mov rbx, rax
    arg 3
    read_file rax
    or_die "read FILE"
    mov r12, rax                        ; where the rest starts
    mov r13, rdx                        ; its length
    xor r15d, r15d                      ; count
    time_mono
    mov rbp, rax
.next:
    regex_find_line rbx, r12, r13
    .if rax == 1
        inc r15
        inc rcx                         ; past the line's '\n'
        .if rcx u> r13
            mov rcx, r13
        .endif
        add r12, rcx
        sub r13, rcx
        jmp .next
    .endif
    time_mono
    sub rax, rbp
    xor edx, edx
    mov ecx, 1000000
    div rcx
    print "%d lines, %d ms\n", r15, rax
    quit 0

; ------------------------------------------------------------------ abi ---
%macro abi 1-6
  inc qword [abi_n]
  __nk_load_c %{2:-1}
  mov [saved_rsp], rsp
  mov rbx, 0x1111111111111111
  mov rbp, 0x2222222222222222
  mov r12, 0x3333333333333333
  mov r13, 0x4444444444444444
  mov r14, 0x5555555555555555
  mov r15, 0x6666666666666666
  call %1
  mov [abi_rax], rax
  pushfq
  pop rax
  shr eax, 10                           ; DF
  and eax, 1
  cmp rsp, [saved_rsp]
  setne cl
  or al, cl
  mov rcx, 0x1111111111111111
  cmp rbx, rcx
  setne cl
  or al, cl
  mov rcx, 0x2222222222222222
  cmp rbp, rcx
  setne cl
  or al, cl
  mov rcx, 0x3333333333333333
  cmp r12, rcx
  setne cl
  or al, cl
  mov rcx, 0x4444444444444444
  cmp r13, rcx
  setne cl
  or al, cl
  mov rcx, 0x5555555555555555
  cmp r14, rcx
  setne cl
  or al, cl
  mov rcx, 0x6666666666666666
  cmp r15, rcx
  setne cl
  or al, cl
  jz %%ok
  mov rsp, [saved_rsp]
  cld
  inc qword [abi_bad]
  eprint "ABI FAIL %s\n", %%name
  [section .rodata]
  %%name: db %str(%1), 0
  __SECT__
%%ok:
  mov rax, [abi_rax]
%endmacro

section .bss
abi_re:  resq 1
abi_big: resq 1
section .rodata
abi_txt: db "say hello world, foo123 bar", 10, "second line 42", 10, 0
abi_txt_len equ $ - abi_txt - 1
section .text

abi_mode:
    abi nk_regex_compile, "(\w+) (\d+)|wor(ld)", 0
    mov [abi_re], rax
    abi nk_regex_compile, "a(b", 0          ; an error
    abi nk_regex_compile, "x{1000}{1000}", 0
    abi nk_regex_search, qword [abi_re], abi_txt, abi_txt_len
    abi nk_regex_search_from, qword [abi_re], abi_txt, abi_txt_len, 20
    abi nk_regex_exec, qword [abi_re], abi_txt, abi_txt_len, 0, caps
    abi nk_regex_match, qword [abi_re], abi_txt
    abi nk_regex_find_line, qword [abi_re], abi_txt, abi_txt_len
    abi nk_regex_groups, qword [abi_re]
    abi nk_regex_literal, qword [abi_re]
    abi nk_regex_free, qword [abi_re]
    ; a big one: its work area comes from the heap
    abi nk_regex_compile, "(\w{1,300}\s){3}", REGEX_ICASE
    mov [abi_big], rax
    abi nk_regex_search, qword [abi_big], abi_txt, abi_txt_len
    abi nk_regex_exec, qword [abi_big], abi_txt, abi_txt_len, 0, caps
    abi nk_regex_find_line, qword [abi_big], abi_txt, abi_txt_len
    abi nk_regex_free, qword [abi_big]
    abi nk_regex_compile, "hello", REGEX_ICASE | REGEX_MULTILINE
    mov [abi_re], rax
    abi nk_regex_search, qword [abi_re], abi_txt, abi_txt_len
    abi nk_regex_find_line, qword [abi_re], abi_txt, abi_txt_len
    abi nk_regex_free, qword [abi_re]
    print "abi: %d calls, %d failures\n", qword [abi_n], qword [abi_bad]
    quit 0
