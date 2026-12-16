; delete.asm - removing a file or a whole directory tree (rm -r)
;
;   The entry must still be the one scanned (same device and inode, looked
;   at without following a link). A directory is walked with dir_walk,
;   which never follows symbolic links and reports a directory before what
;   is in it; so everything is collected first and removed in reverse
;   order: the contents before their directory. Directories on another
;   file system are not entered (and so not removed).
%include "nkdu.inc"

KSTAT_OK equ 1 / (KStat_size == 144)
%define KSTAT_BYTES 144

; one path to remove
struc Gone
    .path: resq 1                       ; heap copy
    .kind: resq 1                       ; DT_*
endstruc

section .bss
del_error:  resq 1                      ; the first -errno, or 0
del_failed: resq 1                      ; how many could not be removed
del_dev:    resq 1                      ; the file system of the entry
todo:       resb Vec_size               ; Gone items
delpath:    resb PATH_MAX

section .text

; failed(err) - count a failure, keep the first reason
proc failed, err
    inc qword [del_failed]
    .if qword [del_error] == 0
        mov rax, [err]
        mov [del_error], rax
    .endif
endproc

; on_gone(path, type, depth, context) - dir_walk's callback: collect
proc on_gone, path, kind, depth, ctx
    uses rbx, r12
    local st:KSTAT_BYTES
    .if qword [kind] < 0                ; a directory that cannot be read:
        invoke failed, qword [kind]     ; it (and those above it) stay
        return WALK_CONTINUE
    .endif
    .if qword [kind] == DT_DIR
        lea rbx, [st]
        sys_fstatat AT_FDCWD, qword [path], rbx, AT_SYMLINK_NOFOLLOW
        .if rax < 0
            invoke failed, rax
            return WALK_SKIP
        .endif
        mov rax, [rbx + KStat.dev]
        .if rax != qword [del_dev]      ; a mount point: never entered
            invoke failed, -EXDEV
            return WALK_SKIP
        .endif
    .endif
    strlen qword [path]
    lea r12, [rax + 1]
    mem_alloc r12
    mem_copy rax, qword [path], r12
    mov r12, rax
    vec_add todo
    mov [rax + Gone.path], r12
    mov rcx, [kind]
    mov [rax + Gone.kind], rcx
    return WALK_CONTINUE
endproc

; delete_node(node) -> rax = 0: all of it removed; 1: it was not the
;   entry scanned any more (nothing done); -errno: the first failure
;   (some may be removed). Also del_error, del_failed. The tree in
;   memory is not changed: that is the caller's job.
proc delete_node, node
    uses rbx, r12
    local st:KSTAT_BYTES
    mov rbx, [node]
    mov qword [del_error], 0
    mov qword [del_failed], 0
    .if qword [rbx + Node.parent] == 0
        return 1                        ; never the top itself
    .endif
    invoke node_path, rbx, delpath, PATH_MAX
    .if rax u>= PATH_MAX
        return -ENAMETOOLONG
    .endif
    lea r12, [st]
    sys_fstatat AT_FDCWD, delpath, r12, AT_SYMLINK_NOFOLLOW
    .if rax < 0
        return rax
    .endif
    mov rax, [r12 + KStat.dev]
    mov rcx, [r12 + KStat.ino]
    .if rax != qword [rbx + Node.dev] || rcx != qword [rbx + Node.ino]
        return 1
    .endif
    mov [del_dev], rax
    mov eax, [r12 + KStat.mode]
    and eax, 0xF000
    .if eax != 0x4000                   ; not a directory: one unlink
        sys_unlinkat AT_FDCWD, delpath, 0
        .if rax < 0
            invoke failed, rax
            return rax
        .endif
        return 0
    .endif
    vec_init todo, Gone_size
    dir_walk delpath, on_gone, 0
    ; in reverse: what is in a directory before the directory
    mov rbx, [todo + Vec.len]
    .while rbx > 0
        dec rbx
        vec_at todo, rbx
        mov r12, rax
        .if qword [r12 + Gone.kind] == DT_DIR
            sys_unlinkat AT_FDCWD, qword [r12 + Gone.path], AT_REMOVEDIR
        .else
            sys_unlinkat AT_FDCWD, qword [r12 + Gone.path], 0
        .endif
        .if rax < 0
            .if rax != -ENOTEMPTY       ; (its contents failed: counted)
                invoke failed, rax
            .elseif qword [del_failed] == 0
                invoke failed, rax      ; something new appeared in it
            .endif
        .endif
        mem_free qword [r12 + Gone.path]
    .endw
    vec_free todo
    mov rax, [del_error]
endproc
