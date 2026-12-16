; file_test.asm - exercises file.inc; driven by run.sh
;   file_test TMPFILE BIGFILE
%include "io.inc"
%include "file.inc"

cstr content, "alpha", 10, "beta", 10, 10, "gamma"
cstr proc_status, "/proc/self/status"
cstr missing, "/nonexistent/x"

section .bss
cursor: resq 1

section .text
global _start
_start:
    mov r12, [rsp + 16]         ; argv[1]: scratch file
    mov r13, [rsp + 24]         ; argv[2]: big file

    write_file r12, content, content_len
    or_die "write_file"

    read_file r12
    or_die "read_file"
    mov r14, rax
    mov rbx, rdx                ; print_lit is a write syscall: it clobbers rdx
    print_lit "size="
    print_udec rbx
    print_nl
    mov [cursor], r14
.line:
    next_line cursor
    test rax, rax
    jz .lines_done
    mov rbx, rax
    mov r15, rcx
    push rdx
    print_lit "["
    pop rdx
    sys_write STDOUT, rbx, rdx
    print_lit "] nl="
    print_udec r15
    print_nl
    jmp .line
.lines_done:
    free_file r14

    read_file r13               ; bigger than the first guess? grows by mremap
    or_die "read big"
    mov r14, rax
    mov rbx, rdx
    print_lit "big="
    print_udec rbx
    print_nl
    free_file r14

    read_file proc_status       ; st_size is 0 for /proc files
    or_die "read /proc"
    mov [cursor], rax
    mov r14, rax
    next_line cursor
    sys_write STDOUT, rax, 5    ; "Name:"
    print_nl
    free_file r14

    read_file missing
    jerr .expected
    fail "missing file was read?"
.expected:
    eprint_errno
    eprint_lit 10
    sys_exit 0
