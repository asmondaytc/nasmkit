; buf_test.asm - checks for buf.inc (run by tests/checks/buf.sh)
;   buf_test ops < SCRIPT   run buffer operations, one per line (numbers in
;                           hex), and write the result; buf_model.py makes
;                           the script and the bytes it must give:
;     a TEXT     buf_add the rest of the line      s TEXT   buf_str it
;     b N        buf_byte       u N   buf_udec     d N      buf_sdec
;     h N W      buf_hex        p K N TEXT  buf_print with format K
;     r N K C    buf_reserve N, fill K bytes with C, buf_commit K
;     z          buf_cstr (checked)     o   append the buffer to itself
;     c          buf_clear      f    buf_free      i N  free, buf_init N
;     w          buf_flush to stdout    l   print "#LEN\n" to stdout
;   at the end: buf_write to stdout
;   buf_test big MIB        MIB MiB through buf_reserve/commit, buf_add,
;                           buf_print, then one buf_write to stdout while a
;                           timer signal (no SA_RESTART) interrupts it;
;                           stderr: "rc=0 len=N signals=S"
;   buf_test abi            every routine keeps rbx, rbp, r12-r15, rsp, DF
;   buf_test commit         buf_commit past the reserve: must stop the program
;   buf_test oom            buf_reserve 2^62 bytes: must stop the program
%include "buf.inc"
%include "file.inc"
%include "args.inc"
%include "str.inc"

section .bss
b:        resb NkBuf_size
rd:       resb NkReader_size
saved_rsp: resq 1
abi_rax:  resq 1
abi_bad:  resq 1
abi_n:    resq 1
signals:  resq 1
chunk:    resb 4096

section .data
sigact:   dq on_alarm, 0x04000000, restorer, 0      ; handler, SA_RESTORER, restorer, mask
timer:    dq 0, 300, 0, 300                         ; every 300 us

section .text
global _start
_start:
    args_init
    arg 1
    test rax, rax
    jz .usage
    mov rbx, rax
    str_eq rbx, "ops"
    test rax, rax
    jnz ops_mode
    str_eq rbx, "big"
    test rax, rax
    jnz big_mode
    str_eq rbx, "abi"
    test rax, rax
    jnz abi_mode
    str_eq rbx, "commit"
    test rax, rax
    jnz commit_mode
    str_eq rbx, "oom"
    test rax, rax
    jnz oom_mode
.usage:
    fail "usage: buf_test ops|big MIB|abi|commit|oom"

commit_mode:
    buf_reserve b, 10
    mov rbx, [b + NkBuf.cap]
    buf_commit b, rbx                   ; all of it: fine
    print "committed %d\n", rbx
    buf_commit b, 1                     ; one more: stops here
    print "not reached\n"
    quit 0

oom_mode:
    buf_str b, "x"
    mov rax, 1 << 62
    buf_reserve b, rax
    print "not reached\n"
    quit 0

; hexnum: parse a hex number at r14 (skipping one space before it);
; rax = value, r14 moves past it
hexnum:
    cmp byte [r14], ' '
    jne .p
    inc r14
.p: parse_hex r14
    mov r14, rdx
    ret

; text: rax = rest of the line after one space (NUL-terminated), rdx = length
text:
    cmp byte [r14], ' '
    jne .t
    inc r14
.t: mov rax, r14
    mov rdx, r15
    sub rdx, r14
    ret

; ------------------------------------------------------------------ ops ---
; r14 = cursor in the line, r15 = end of the line (where the NUL is put)
ops_mode:
    reader_init rd, STDIN
.line:
    read_line rd
    test rax, rax
    jz .end
    jerr .rerr
    mov r14, rax
    lea r15, [rax + rdx]
    mov byte [r15], 0                   ; the newline becomes a NUL
    movzx ebx, byte [r14]
    inc r14
    cmp bl, 'a'
    je .op_a
    cmp bl, 's'
    je .op_s
    cmp bl, 'b'
    je .op_b
    cmp bl, 'u'
    je .op_u
    cmp bl, 'd'
    je .op_d
    cmp bl, 'h'
    je .op_h
    cmp bl, 'p'
    je .op_p
    cmp bl, 'r'
    je .op_r
    cmp bl, 'z'
    je .op_z
    cmp bl, 'o'
    je .op_o
    cmp bl, 'c'
    je .op_c
    cmp bl, 'f'
    je .op_f
    cmp bl, 'i'
    je .op_i
    cmp bl, 'w'
    je .op_w
    cmp bl, 'l'
    je .op_l
    fail "buf_test: unknown operation"
.rerr:
    die "buf_test: reading the script"

.op_a:
    call text
    buf_add b, rax, rdx
    jmp .line
.op_s:
    call text
    buf_str b, rax
    jmp .line
.op_b:
    call hexnum
    buf_byte b, rax
    jmp .line
.op_u:
    call hexnum
    buf_udec b, rax
    jmp .line
.op_d:
    call hexnum
    buf_sdec b, rax
    jmp .line
.op_h:
    call hexnum
    mov rbx, rax
    call hexnum
    buf_hex b, rbx, rax
    jmp .line
.op_o:
    buf_add b, [b + NkBuf.data], [b + NkBuf.len]
    jmp .line
.op_c:
    buf_clear b
    jmp .line
.op_f:
    buf_free b
    jmp .line
.op_i:
    call hexnum
    mov rbx, rax
    buf_free b
    buf_init b, rbx
    mov rax, [b + NkBuf.cap]
    cmp rax, rbx
    jb .bad_init
    cmp qword [b + NkBuf.len], 0
    jne .bad_init
    jmp .line
.bad_init:
    fail "buf_test: buf_init: wrong capacity or length"
.op_w:
    buf_flush b, STDOUT
    test rax, rax
    jnz .bad_write
    cmp qword [b + NkBuf.len], 0
    jne .bad_write
    jmp .line
.bad_write:
    fail "buf_test: buf_flush"
.op_l:
    mov rax, [b + NkBuf.len]
    cmp rax, [b + NkBuf.cap]
    ja .bad_cap
    print "#%d\n", rax
    jmp .line
.bad_cap:
    fail "buf_test: len > cap"
.op_z:
    mov rbx, [b + NkBuf.len]
    buf_cstr b
    cmp rax, [b + NkBuf.data]
    jne .bad_z
    cmp rbx, [b + NkBuf.len]
    jne .bad_z
    cmp byte [rax + rbx], 0
    jne .bad_z
    jmp .line
.bad_z:
    fail "buf_test: buf_cstr"
.op_r:                                  ; r N K C
    call hexnum
    mov r12, rax                        ; N
    call hexnum
    mov r13, rax                        ; K
    call hexnum
    mov rbx, rax                        ; C
    buf_reserve b, r12
    mov rcx, [b + NkBuf.data]
    add rcx, [b + NkBuf.len]
    cmp rax, rcx
    jne .bad_r
    mov rcx, [b + NkBuf.cap]
    sub rcx, [b + NkBuf.len]
    cmp rcx, r12
    jb .bad_r
    mem_set rax, rbx, r13
    buf_commit b, r13
    jmp .line
.bad_r:
    fail "buf_test: buf_reserve"
.op_p:                                  ; p K N TEXT
    call hexnum
    mov r12, rax                        ; K
    call hexnum
    mov r13, rax                        ; N
    call text
    mov rbx, rax                        ; TEXT, length in rdx
    push rdx
    push qword [b + NkBuf.len]
    cmp r12, 0
    jne .p1
    buf_print b, "%d|%5u|%-6x|%08X;", r13, r13, r13, r13
    jmp .pdone
.p1:cmp r12, 1
    jne .p2
    buf_print b, "[%s][%12s][%-5.3s];", rbx, rbx, rbx
    jmp .pdone
.p2:cmp r12, 2
    jne .p3
    buf_print b, "%c%c%%%o;", r13, r13, r13
    jmp .pdone
.p3:cmp r12, 3
    jne .p4
    mov rcx, [rsp + 8]
    buf_print b, "%S|%b;", rbx, rcx, r13
    jmp .pdone
.p4:cmp r12, 4
    jne .p5
    buf_print b, "%300d;", r13
    jmp .pdone
.p5:buf_print b, "%p %+d % d;", r13, r13, r13
.pdone:
    pop rcx                             ; len before
    pop rdx
    mov rdx, [b + NkBuf.len]
    sub rdx, rcx
    cmp rax, rdx
    jne .bad_p
    jmp .line
.bad_p:
    fail "buf_test: buf_print returned a wrong count"

.end:
    buf_write b, STDOUT
    test rax, rax
    jnz .bad_end
    buf_free b
    quit 0
.bad_end:
    die "buf_test: buf_write"

; ------------------------------------------------------------------ big ---
on_alarm:
    inc qword [signals]
    ret
restorer:
    mov eax, 15                         ; rt_sigreturn
    syscall

big_mode:
    arg 2
    parse_udec rax
    mov r15, rax                        ; MiB
    xor r12d, r12d
.fill:                                  ; MiB i: half reserve/commit, half buf_add
    cmp r12, r15
    jae .print
    mov rax, r12
    xor edx, edx
    mov ecx, 26
    div rcx
    lea r13, [rdx + 'A']                ; the letter for this MiB
    buf_reserve b, 524288
    mem_set rax, r13, 524288
    buf_commit b, 524288
    mem_set chunk, r13, 4096
    mov ebx, 128
.add:
    buf_add b, chunk, 4096
    dec ebx
    jnz .add
    inc r12
    jmp .fill
.print:                                 ; plus 3 big formatted pieces
    buf_print b, "%1000000d|%-1000000s|%S", r15, s_abi, chunk, 4096
    ; now write it all with a timer interrupting the write
    mov eax, 13                         ; rt_sigaction(SIGALRM, &sigact, 0, 8)
    mov edi, 14
    lea rsi, [sigact]
    xor edx, edx
    mov r10d, 8
    syscall
    or_die "rt_sigaction"
    mov eax, 38                         ; setitimer(ITIMER_REAL, &timer, 0)
    xor edi, edi
    lea rsi, [timer]
    xor edx, edx
    syscall
    or_die "setitimer"
    buf_write b, STDOUT
    mov rbx, rax
    mem_set timer, 0, 32
    mov eax, 38                         ; timer off
    xor edi, edi
    lea rsi, [timer]
    xor edx, edx
    syscall
    eprint "rc=%d len=%d signals=%d\n", rbx, [b + NkBuf.len], [signals]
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
fmt_abi: db "%d %s %x %f %S", 0
s_abi:   db "text", 0
section .bss
abi_args: resq 6
section .text

abi_mode:
    mov qword [abi_args], -5
    mov qword [abi_args + 8], s_abi
    mov qword [abi_args + 16], 255
    mov rax, 0x400921FB54442D18
    mov [abi_args + 24], rax
    mov qword [abi_args + 32], s_abi
    mov qword [abi_args + 40], 4
    abi nk_buf_init, b, 0
    abi nk_buf_init, b, 100
    abi nk_buf_add, b, s_abi, 4
    abi nk_buf_add, b, s_abi, 0
    abi nk_buf_str, b, s_abi
    abi nk_buf_byte, b, 'x'
    abi nk_buf_udec, b, 12345
    abi nk_buf_sdec, b, -12345
    abi nk_buf_hex, b, 0xbeef, 8
    abi nk_vbprint, b, fmt_abi, abi_args, 6
    abi nk_buf_reserve, b, 100000
    abi nk_buf_commit, b, 10
    abi nk_buf_cstr, b
    abi nk_buf_write, b, -1             ; EBADF
    abi nk_buf_flush, b, -1
    abi nk_buf_clear, b
    abi nk_buf_free, b
    abi nk_buf_str, b, s_abi            ; from empty after free
    abi nk_buf_free, b
    print "abi: %d calls, %d failures\n", [abi_n], [abi_bad]
    quit 0
