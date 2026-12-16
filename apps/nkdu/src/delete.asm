; delete.asm - removing a file or a whole directory tree (rm -r)
;
;   The entry must still be the one scanned (same device and inode, looked
;   at without following a link). Then remove_tree does the work: it never
;   follows symbolic links, removes everything relative to the directory
;   it is in, goes on after a failure, and with REMOVE_XDEV never enters a
;   directory on another file system (that one, and those above it, stay).
%include "nkdu.inc"

KSTAT_OK equ 1 / (KStat_size == 144)
%define KSTAT_BYTES 144

section .bss
del_error:  resq 1                      ; the first -errno, or 0
del_failed: resq 1                      ; how many could not be removed
delpath:    resb PATH_MAX

section .text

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
    remove_tree delpath, REMOVE_XDEV
    mov [del_error], rax
    mov [del_failed], rdx
endproc
