; walktree_test.asm - the walk entry (NkWalkEntry), WALK_POST and
; remove_tree of dir.inc; driven by tests/checks/walktree.sh and
; tests/walktree_check.py
;   walktree_test walk DIR THREADS FLAGS SKIPNAME
;       THREADS "s": dir_walk, else dir_walk_parallel with that many
;       threads; FLAGS 0 or 1 (WALK_POST); SKIPNAME "-": none. One line
;       per call, tab-separated:
;         KIND DEPTH TYPE PATH  NAME  SAME  PARENT  DATA
;       KIND B (before), A (after), E (error); SAME = "same" if
;       fstatat(dirfd, name) and fstatat(AT_FDCWD, path) find the same
;       inode (both without following links); PARENT / DATA = the strings
;       stored ("-" for 0). A directory's B call stores a copy of its path
;       in .data. Last line: "result R errors N".
;   walktree_test rm PATH [xdev]  -> "RAX RDX" of remove_tree
%include "dir.inc"
%include "args.inc"
%include "fmt.inc"
%include "thread.inc"
%include "heap.inc"

%define STATSZ 144

section .bss
skipname: resq 1
outlock:  resd 1

section .text
global _start

_start:
    args_init
    arg 1
    test rax, rax
    jz .usage
    mov rbx, rax
    str_eq rbx, "walk"
    test rax, rax
    jnz do_walk
    str_eq rbx, "rm"
    test rax, rax
    jnz do_rm
.usage:
    fail "usage: walktree_test walk DIR THREADS FLAGS SKIP | rm PATH [xdev]"

; same(dirfd, name, path) -> rax = 1 if both name the same inode
proc same, dirfd, name, path
    uses rbx, r12
    local sta:STATSZ, stb:STATSZ
    lea rbx, [sta]
    sys_fstatat qword [dirfd], qword [name], rbx, AT_SYMLINK_NOFOLLOW
    .if rax < 0
        return 0
    .endif
    lea r12, [stb]
    sys_fstatat AT_FDCWD, qword [path], r12, AT_SYMLINK_NOFOLLOW
    .if rax < 0
        return 0
    .endif
    mov rax, [rbx]                      ; st_dev
    mov rcx, [rbx + 8]                  ; st_ino
    .if rax != qword [r12] || rcx != qword [r12 + 8]
        return 0
    .endif
    return 1
endproc

; or_dash(s) -> rax = s, or "-" for 0
proc or_dash, s
    mov rax, [s]
    .if rax == 0
        lea rax, [dash]
    .endif
endproc

; visit(path, type, depth, ctx, entry) - the callback
proc visit, path, type, depth, ctx, ent
    uses rbx, r12, r13, r14, r15
    mov rbx, [ent]
    mov rax, [path]
    mov rcx, [type]
    mov rdx, [depth]
    .if rax != qword [rbx + NkWalkEntry.path] || rcx != qword [rbx + NkWalkEntry.type] || rdx != qword [rbx + NkWalkEntry.depth] || qword [ctx] != 1234
        fail "callback: arguments and entry differ"
    .endif
    test rbp, 15                        ; rsp was 16-aligned at the call
    .if !zero
        fail "callback: stack not aligned"
    .endif
    ; a directory's before call: its path, copied, is its data
    .if qword [rbx + NkWalkEntry.after] == 0 && qword [type] == DT_DIR
        strlen qword [path]
        lea r12, [rax + 1]
        mem_alloc r12
        mov [rbx + NkWalkEntry.data], rax
        mem_copy rax, qword [path], r12
    .endif
    lea r12, [kind_b]
    .if qword [rbx + NkWalkEntry.after] != 0
        lea r12, [kind_a]
    .elseif qword [type] < 0
        lea r12, [kind_e]
    .endif
    invoke same, qword [rbx + NkWalkEntry.dirfd], qword [rbx + NkWalkEntry.name], qword [path]
    lea r13, [s_diff]
    .if rax != 0
        lea r13, [s_same]
    .endif
    invoke or_dash, qword [rbx + NkWalkEntry.parent]
    mov r14, rax
    invoke or_dash, qword [rbx + NkWalkEntry.data]
    mov r15, rax
    mutex_lock outlock
    print "%s %d %d %s\t%s\t%s\t%s\t%s\n", r12, qword [depth], qword [type], qword [path], \
          qword [rbx + NkWalkEntry.name], r13, r14, r15
    mutex_unlock outlock
    .if qword [rbx + NkWalkEntry.after] == 0
        path_base qword [path]
        str_eq rax, qword [skipname]
        .if rax != 0
            return WALK_SKIP
        .endif
    .endif
    return WALK_CONTINUE
endproc

do_walk:
    arg 5
    mov [skipname], rax
    arg 4
    parse_udec rax
    mov r13, rax                        ; flags
    arg 2
    mov r12, rax                        ; dir
    arg 3
    mov rbx, rax
    str_eq rbx, "s"
    .if rax != 0
        dir_walk r12, visit, 1234, r13
    .else
        parse_udec rbx
        dir_walk_parallel r12, visit, 1234, rax, r13
    .endif
    print "result %d errors %d\n", rax, rdx
    quit 0

do_rm:
    xor ebx, ebx
    arg 3
    .if rax != 0
        mov ebx, REMOVE_XDEV
    .endif
    arg 2
    remove_tree rax, rbx
    print "%d %d\n", rax, rdx
    quit 0

section .rodata
dash:   db "-", 0
kind_b: db "B", 0
kind_a: db "A", 0
kind_e: db "E", 0
s_same: db "same", 0
s_diff: db "diff", 0
