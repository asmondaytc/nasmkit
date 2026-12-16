; ini_test.asm - checks for ini.inc (run by tests/checks/ini.sh via ini_model.py)
;   ini_test load FILE [QUERIES]   ini_load FILE
;   ini_test parse FILE [QUERIES]  read the file, ini_parse it, then overwrite
;                                  and free the text (the handle must not use it)
;   Prints "error RC LINE" or "count N" and one line per key:
;   SECTION 0x1f KEY 0x1f VALUE. Then one line per query (tab-separated):
;     g SEC KEY       -> "g =VALUE" or "g none"
;     n SEC KEY DEF   -> "n VALUE FOUND"    (ini_get_num)
;     b SEC KEY DEF   -> "b VALUE FOUND"    (ini_get_bool)
;   ini_test abi FILE  every routine keeps rbx, rbp, r12-r15, rsp, DF
%include "ini.inc"
%include "file.inc"
%include "args.inc"
%include "str.inc"
%include "fmt.inc"

section .bss
saved_rsp: resq 1
abi_rax:  resq 1
abi_bad:  resq 1
abi_n:    resq 1
qcur:     resq 1
fields:   resq 4

section .text
global _start
_start:
    args_init
    arg 1
    test rax, rax
    jz .usage
    mov rbx, rax
    arg 2
    test rax, rax
    jz .usage
    mov r12, rax                        ; FILE
    str_eq rbx, "load"
    test rax, rax
    jnz .load
    str_eq rbx, "parse"
    test rax, rax
    jnz .parse
    str_eq rbx, "abi"
    test rax, rax
    jnz abi_mode
.usage:
    fail "usage: ini_test load|parse|abi FILE [QUERIES]"

.load:
    ini_load r12
    jmp .loaded
.parse:
    read_file r12
    or_die "ini_test: read"
    mov r13, rax
    mov r14, rdx
    ini_parse r13, r14
    mov r12, rax
    mov r15, rdx
    mem_set r13, 'X', r14               ; the handle must have its own copy
    free_file r13
    mov rax, r12
    mov rdx, r15
.loaded:
    cmp rax, -4095
    jb .ok
    print "error %d %d\n", rax, rdx
    quit 0
.ok:
    mov rbx, rax                        ; the handle
    ini_count rbx
    print "count %d\n", rax
    xor r12d, r12d
.dump:
    ini_at rbx, r12
    test rax, rax
    jz .dumped
    print "%s%c%s%c%s%c%d\n", rax, 31, rdx, 31, rcx, 31, r8
    inc r12
    jmp .dump
.dumped:
    ini_at rbx, -1                      ; out of range: all four 0
    or rax, rdx
    or rax, rcx
    or rax, r8
    jz .queries
    fail "ini_at out of range did not give 0"

.queries:
    arg 3
    test rax, rax
    jz .end
    read_file rax
    or_die "ini_test: queries"
    mov [qcur], rax
.q:
    next_line qcur
    test rax, rax
    jz .end
    mov byte [rax + rdx], 0             ; (the newline or the end NUL)
    ; split at tabs into fields[0..3]
    lea r13, [fields]
    mov r14, rax
    mov r15, 4
.split:
    mov [r13], r14
    add r13, 8
    dec r15
    jz .split_done
    str_chr r14, 9
    test rax, rax
    jz .split_done
    mov byte [rax], 0
    lea r14, [rax + 1]
    jmp .split
.split_done:
    mov r12, [fields]
    cmp byte [r12], 'g'
    je .q_get
    parse_sdec [fields + 24]
    mov r12, rax                        ; default
    mov rax, [fields]
    cmp byte [rax], 'n'
    je .q_num
    ini_get_bool rbx, [fields + 8], [fields + 16], r12
    print "b %d %d\n", rax, rdx
    jmp .q
.q_num:
    ini_get_num rbx, [fields + 8], [fields + 16], r12
    print "n %d %d\n", rax, rdx
    jmp .q
.q_get:
    ini_get rbx, [fields + 8], [fields + 16]
    test rax, rax
    jz .q_none
    print "g =%s\n", rax
    jmp .q
.q_none:
    print "g none\n"
    jmp .q
.end:
    ini_free rbx
    quit 0

; ------------------------------------------------------------------ abi ---
%macro abi 1-6
  inc qword [abi_n]
  mov rbx, 0x1111111111111111
  mov rbp, 0x2222222222222222
  mov r12, 0x3333333333333333
  mov r13, 0x4444444444444444
  mov r14, 0x5555555555555555
  mov r15, 0x6666666666666666
  mov [saved_rsp], rsp
  %if %0 > 1
    __nk_load_c %{2:-1}
  %endif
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

section .rodata
text1:  db "top = 1", 10, "[s]", 10, "k = yes", 10, "n = 0x10", 10, 'q = " a ; b "', 10
text1_len equ $ - text1
text2:  db "[s]", 10, "bad line", 10
text2_len equ $ - text2
sec_s:  db "s", 0
key_k:  db "k", 0
key_n:  db "n", 0
key_q:  db "q", 0
nofile: db "/nonexistent/x.ini", 0
section .bss
h1:     resq 1
section .text

abi_mode:
    mov [h1], r12
    abi nk_ini_load, [h1]
    mov [h1], rax
    abi nk_ini_free, [h1]
    abi nk_ini_load, nofile
    abi nk_ini_parse, text2, text2_len
    abi nk_ini_parse, text1, text1_len
    mov [h1], rax
    abi nk_ini_get, [h1], sec_s, key_q
    abi nk_ini_get, [h1], 0, key_q
    abi nk_ini_get_num, [h1], sec_s, key_n, 5
    abi nk_ini_get_num, [h1], sec_s, key_k, 5
    abi nk_ini_get_bool, [h1], sec_s, key_k, 0
    abi nk_ini_get_bool, [h1], sec_s, key_n, 0
    abi nk_ini_count, [h1]
    abi nk_ini_at, [h1], 1
    abi nk_ini_at, [h1], 99
    abi nk_ini_free, [h1]
    abi nk_ini_free, 0
    print "abi: %d calls, %d failures\n", [abi_n], [abi_bad]
    quit 0
