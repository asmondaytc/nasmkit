; dir_test.asm - exercises dir.inc; driven by tests/checks/dir.sh
;   dir_test glob   < "PATTERN<tab>STRING" lines    -> 1 / 0 per line
;   dir_test path   < "A<tab>B<tab>SIZE" lines      -> join|base|dir|ext
;   dir_test list DIR                               -> "TYPE NAME" lines
;   dir_test walk DIR STOPNAME SKIPNAME             -> "DEPTH TYPE PATH" lines
;   dir_test pwalk DIR STOPNAME SKIPNAME THREADS    the same, dir_walk_parallel
;   dir_test stat PATH...                           -> "type size isdir"
%include "dir.inc"
%include "file.inc"
%include "args.inc"
%include "fmt.inc"
%include "thread.inc"

section .bss
rd:       resb NkReader_size
out:      resb PATH_MAX
stopname: resq 1
skipname: resq 1
outlock:  resd 1              ; long paths: print writes 512 bytes at a time

section .text
global _start
_start:
    args_init
    arg 1
    test rax, rax
    jz .usage
    mov rbx, rax
    str_eq rbx, "glob"
    test rax, rax
    jnz do_glob
    str_eq rbx, "path"
    test rax, rax
    jnz do_path
    str_eq rbx, "list"
    test rax, rax
    jnz do_list
    str_eq rbx, "walk"
    test rax, rax
    jnz do_walk
    str_eq rbx, "pwalk"
    test rax, rax
    jnz do_pwalk
    str_eq rbx, "stat"
    test rax, rax
    jnz do_stat
.usage:
    fail "usage: dir_test glob|path|list|walk|pwalk|stat ..."

; split the line rax (length rdx) at tabs: NULs instead of the newline and
; the tabs; rax = the line again
proc split_line, line, len
    mov rax, [line]
    mov rcx, [len]
    mov byte [rax + rcx], 0
.tabs:
    .while rcx
        dec rcx
        .if byte [rax + rcx] == 9
            mov byte [rax + rcx], 0
        .endif
    .endw
endproc

do_glob:
    reader_init rd, STDIN
.line:
    read_line rd
    test rax, rax
    jz .done
    invoke split_line, rax, rdx
    mov rbx, rax                        ; pattern
    strlen rbx
    lea r12, [rbx + rax + 1]            ; string
    glob_match rbx, r12
    print "%d\n", rax
    jmp .line
.done:
    quit 0

do_path:
    reader_init rd, STDIN
.line:
    read_line rd
    test rax, rax
    jz .done
    invoke split_line, rax, rdx
    mov rbx, rax                        ; A
    strlen rbx
    lea r12, [rbx + rax + 1]            ; B
    strlen r12
    lea rax, [r12 + rax + 1]
    parse_udec rax
    mov r13, rax                        ; SIZE
    mov byte [out], 0                   ; SIZE 0 writes nothing
    path_join out, rbx, r12, r13
    mov r14, rax
    print "%d:%s|", r14, out
    path_base rbx
    print "%s|", rax
    mov byte [out], 0
    path_dir out, rbx, r13
    mov r14, rax
    print "%d:%s|", r14, out
    path_ext rbx
    print "%s\n", rax
    jmp .line
.done:
    quit 0

do_list:
    arg 2
    dir_open rax
    or_die "dir_open"
    mov rbx, rax
.next:
    dir_next rbx
    test rax, rax
    jz .end
    or_die "dir_next"
    print "%d %s\n", rdx, rax
    jmp .next
.end:
    dir_close rbx
    or_die "dir_close"
    quit 0

; the walk callback: print, stop at STOPNAME, do not enter SKIPNAME
proc show, path, type, depth, ctx
    uses rbx
    .if qword [ctx] != 1234 || qword [stopname] == 0
        fail "callback: wrong context"
    .endif
    test rbp, 15                        ; rsp was 16-aligned at the call
    .if !zero
        fail "callback: stack not aligned"
    .endif
    .if qword [type] < 0
        mov rax, [type]
        neg rax
        mov rbx, rax
        mutex_lock outlock
        print "%d E%d %s\n", qword [depth], rbx, qword [path]
        mutex_unlock outlock
        return WALK_CONTINUE
    .endif
    mutex_lock outlock
    print "%d %d %s\n", qword [depth], qword [type], qword [path]
    mutex_unlock outlock
    path_base qword [path]
    mov rbx, rax
    str_eq rbx, qword [stopname]
    .if rax
        return WALK_STOP
    .endif
    str_eq rbx, qword [skipname]
    .if rax
        return WALK_SKIP
    .endif
    return WALK_CONTINUE
endproc

do_walk:
    arg 3
    mov [stopname], rax
    arg 4
    mov [skipname], rax
    arg 2
    dir_walk rax, show, 1234
    print "result %d errors %d\n", rax, rdx
    quit 0

do_pwalk:
    arg 3
    mov [stopname], rax
    arg 4
    mov [skipname], rax
    arg 5
    parse_udec rax
    mov rbx, rax
    arg 2
    dir_walk_parallel rax, show, 1234, rbx
    print "result %d errors %d\n", rax, rdx
    quit 0

do_stat:
    mov r12, 2
.next:
    arg r12
    test rax, rax
    jz .done
    mov rbx, rax
    file_type rbx
    mov r13, rax
    file_size rbx
    mov r14, rax
    is_dir rbx
    print "%d %d %d\n", r13, r14, rax
    inc r12
    jmp .next
.done:
    quit 0
