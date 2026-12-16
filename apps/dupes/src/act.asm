; act.asm - doing something about the copies: -D deletes them, -L replaces
; them with hard links to the copy that is kept
;
; act_plan shows exactly what would happen; act_apply does it, and checks
; every file again just before: still the same file (device, inode, size,
; modification time to the nanosecond) and still the same bytes as the copy
; that is kept. Anything that changed since the scan is left alone.
%include "dupes.inc"

section .bss
opt_mode:   resq 1                      ; MODE_*
opt_rule:   resq 1                      ; RULE_*
opt_prefer: resq MAX_PREFER             ; -K folders
nprefer:    resq 1
plan_files: resq 1                      ; copies to remove
plan_names: resq 1                      ; their names (hard links included)
plan_bytes: resq 1                      ; space that will be freed
plan_del:   resq 1                      ; of plan_files: to delete
plan_lnk:   resq 1                      ;                to link
done_files: resq 1
done_names: resq 1
done_bytes: resq 1
skipped:    resq 1                      ; files left alone at the last check
tmp_count:  resq 1
mypid:      resq 1
cur_file:   resq 1                      ; the copy being handled, or 0
cur_ok:     resq 1                      ; 1 while all its names went fine
cur_names:  resq 1                      ; its names in this group
lst:        resb STAT_SIZE
tmppath:    resb PATH_MAX
tmpdir:     resb PATH_MAX
sizebuf:    resb 32
answer:     resb 16

section .rodata
rule_names: dq r_oldest, r_newest, r_shortest, r_first
cstr r_oldest, "the oldest copy (-k oldest)"
cstr r_newest, "the newest copy (-k newest)"
cstr r_shortest, "the copy with the shortest path (-k shortest)"
cstr r_first, "the first copy in path order (-k first)"
units: db "KiB", 0, "MiB", 0, "GiB", 0, "TiB", 0

section .text

; human(n, buf): "123 B", "4.5 KiB" ... (as in main.asm)
proc human2, n, buf
    uses rbx, r12
    mov rax, [n]
    .if rax u< 1024
        sprint qword [buf], 32, "%d B", rax
        return
    .endif
    mov rbx, 1024
    xor r12d, r12d
    .while 1
        mov rax, rbx
        shl rax, 10
        .break rax u> qword [n]
        .break r12 >= 3
        mov rbx, rax
        inc r12
    .endw
    mov rax, [n]
    mov rcx, 10
    mul rcx
    mov rcx, rbx
    shr rcx, 1
    add rax, rcx
    adc rdx, 0
    div rbx
    xor edx, edx
    mov rcx, 10
    div rcx
    lea rcx, [units + r12*4]
    sprint qword [buf], 32, "%d.%d %s", rax, rdx, rcx
endproc

; skip_dot(p) -> rax = p without leading "./"
proc skip_dot, p
    mov rax, [p]
    .while byte [rax] == '.'
        .break byte [rax + 1] != '/'
        add rax, 2
        .while byte [rax] == '/'
            inc rax
        .endw
    .endw
endproc

; preferred(path) -> rax = 1 if path is inside one of the -K folders
proc preferred, path
    uses rbx, r12, r13
    invoke skip_dot, qword [path]
    mov r12, rax
    xor ebx, ebx
    .while rbx < qword [nprefer]
        invoke skip_dot, qword [opt_prefer + rbx*8]
        mov r13, rax
        str_starts r12, r13
        .if rax != 0
            strlen r13
            movzx eax, byte [r12 + rax]
            .if rax == '/'
                return 1
            .endif
            .if rax == 0
                return 1
            .endif
        .endif
        inc rbx
    .endw
    return 0
endproc

; better(a, b) -> rax = 1 if file a should be kept rather than file b
proc better, a, b
    uses rbx, r12, r13
    mov r12, [a]
    mov r13, [b]
    .if qword [nprefer] != 0
        invoke preferred, qword [r12 + File.path]
        mov rbx, rax
        invoke preferred, qword [r13 + File.path]
        .if rbx != rax
            mov rax, rbx                ; the one inside a -K folder wins
            return
        .endif
    .endif
    mov rax, [opt_rule]
    .if rax == RULE_SHORTEST
        strlen qword [r12 + File.path]
        mov rbx, rax
        strlen qword [r13 + File.path]
        .if rbx u< rax
            return 1
        .endif
        return 0
    .endif
    .if rax == RULE_FIRST
        return 0                        ; files come in path order already
    .endif
    ; oldest / newest: (seconds, nanoseconds)
    mov rcx, [r12 + File.mtime]
    mov rdx, [r13 + File.mtime]
    .if rcx == rdx
        mov rcx, [r12 + File.mtns]
        mov rdx, [r13 + File.mtns]
    .endif
    .if rcx == rdx
        return 0
    .endif
    .if qword [opt_rule] == RULE_OLDEST
        .if rcx < rdx
            return 1
        .endif
    .else
        .if rcx > rdx
            return 1
        .endif
    .endif
    return 0
endproc

; file_of(group, j) -> rax = address of the j-th item of the group
%macro file_of 2
    mov rax, [%1 + Group.first]
    add rax, %2
    imul rax, File_size
    add rax, [files + Vec.data]
%endmacro

; names_of(group, j) -> rax = how many names file j has in the group
;   (itself and the hard links right after it)
proc names_of, g, j
    uses rbx, r12
    mov r12, [g]
    mov rbx, [j]
    xor ecx, ecx
    .repeat
        inc rcx
        inc rbx
        .break rbx >= qword [r12 + Group.total]
        file_of r12, rbx
    .until qword [rax + File.state] != FS_LINK
    mov rax, rcx
endproc

; ---- choosing what happens ---------------------------------------------------

; act_rule_group(group, action) - keep one file of the group by the -k/-K
;   rule; every other copy gets ACTION (ACT_DELETE or ACT_LINK)
proc act_rule_group, g, action
    uses rbx, r12, r13, r14, r15
    mov r12, [g]
    mov r14, -1                         ; the best so far (an item index)
    xor r13d, r13d
    .while r13 < qword [r12 + Group.total]
        file_of r12, r13
        mov r15, rax
        .if qword [r15 + File.state] != FS_LINK
            .if r14 < 0
                mov r14, r13
            .else
                file_of r12, r14
                invoke better, r15, rax
                .if rax != 0
                    mov r14, r13
                .endif
            .endif
        .endif
        inc r13
    .endw
    xor r13d, r13d
    .while r13 < qword [r12 + Group.total]
        file_of r12, r13
        mov rcx, [action]
        .if r13 == r14
            mov rcx, ACT_KEEP
        .endif
        mov [rax + File.action], rcx
        inc r13
    .endw
endproc

; act_choose(action) - the rule for every group (-D, -L), or, with
;   ACT_KEEP, nothing marked at all (the start of -i)
proc act_choose, action
    uses rbx, r12
    xor ebx, ebx
    .while rbx < qword [groups + Vec.len]
        vec_at groups, rbx
        mov r12, rax
        .if qword [action] == ACT_KEEP
            xor ecx, ecx
            .while rcx < qword [r12 + Group.total]
                file_of r12, rcx
                mov qword [rax + File.action], ACT_KEEP
                inc rcx
            .endw
        .else
            invoke act_rule_group, r12, qword [action]
        .endif
        inc rbx
    .endw
endproc

; keep_ref(group) -> rax = address of the group's first kept file (the copy
;   others are compared with and linked to), or 0 if none is kept
proc keep_ref, g
    uses rbx, r12
    mov r12, [g]
    xor ebx, ebx
    .while rbx < qword [r12 + Group.total]
        file_of r12, rbx
        .if qword [rax + File.state] != FS_LINK
            .if qword [rax + File.action] == ACT_KEEP
                return
            .endif
        .endif
        inc rbx
    .endw
    return 0
endproc

; ---- the plan -----------------------------------------------------------------

; act_plan() -> rax = copies to remove (also in plan_files)
proc act_plan
    uses rbx, r12, r13, r14, r15
    local ndel, nlnk
    mov qword [ndel], 0
    mov qword [nlnk], 0
    mov qword [plan_files], 0
    mov qword [plan_names], 0
    mov qword [plan_bytes], 0
    .if qword [opt_mode] != MODE_CHOOSE
        mov rax, [opt_rule]
        print "Keeping %s", qword [rule_names + rax*8]
        .if qword [nprefer] != 0
            print ", preferring copies in the -K folders"
        .endif
        print ".\n\n"
    .endif
    xor ebx, ebx
    .while rbx < qword [groups + Vec.len]
        vec_at groups, rbx
        mov r12, rax
        ; groups where nothing changes are not shown (the chooser)
        xor r13d, r13d
        xor ecx, ecx
        .while r13 < qword [r12 + Group.total]
            file_of r12, r13
            .if qword [rax + File.action] != ACT_KEEP
                inc rcx
            .endif
            inc r13
        .endw
        .if rcx == 0
            inc rbx
            .continue
        .endif
        invoke human2, qword [r12 + Group.size], sizebuf
        print "%d identical files, %s each:\n", qword [r12 + Group.count], sizebuf
        xor r13d, r13d
        xor r15d, r15d                  ; the action of the file whose names these are
        .while r13 < qword [r12 + Group.total]
            file_of r12, r13
            mov r14, rax
            .if qword [r14 + File.state] != FS_LINK
                mov r15, [r14 + File.action]
                .if r15 == ACT_KEEP
                    print "  keep    %s\n", qword [r14 + File.path]
                .else
                    invoke names_of, r12, r13
                    add [plan_names], rax
                    inc qword [plan_files]
                    .if rax == qword [r14 + File.nlink]
                        mov rcx, [r12 + Group.size]
                        add [plan_bytes], rcx
                    .endif
                    .if r15 == ACT_DELETE
                        inc qword [ndel]
                        print "  delete  %s\n", qword [r14 + File.path]
                    .else
                        inc qword [nlnk]
                        print "  link    %s\n", qword [r14 + File.path]
                    .endif
                    ; names outside the folders searched keep the data alive
                    invoke names_of, r12, r13
                    mov rdx, [r14 + File.nlink]
                    .if rdx > rax
                        sub rdx, rax
                        print "          (it has %d more names outside the folders searched: no space is freed)\n", rdx
                    .endif
                .endif
            .else
                .if r15 == ACT_KEEP
                    print "          also named %s (kept)\n", qword [r14 + File.path]
                .elseif r15 == ACT_DELETE
                    print "  delete  %s (another name of the file above)\n", qword [r14 + File.path]
                .else
                    print "  link    %s (another name of the file above)\n", qword [r14 + File.path]
                .endif
            .endif
            inc r13
        .endw
        print_nl
        inc rbx
    .endw
    invoke human2, qword [plan_bytes], sizebuf
    .if qword [nlnk] == 0
        print "Plan: delete %d files (%d names), freeing %s.\n", qword [plan_files], qword [plan_names], sizebuf
    .elseif qword [ndel] == 0
        print "Plan: replace %d files with hard links to the copy kept (%d names), freeing %s.\n", qword [plan_files], qword [plan_names], sizebuf
    .else
        print "Plan: delete %d files and replace %d with hard links to the copy kept (%d names), freeing %s.\n", qword [ndel], qword [nlnk], qword [plan_names], sizebuf
    .endif
    mov rax, [ndel]
    mov [plan_del], rax
    mov rax, [nlnk]
    mov [plan_lnk], rax
    mov rax, [plan_files]
endproc

; ---- asking -------------------------------------------------------------------

; confirm() -> rax = 1 if the user typed "yes" on the terminal
proc confirm
    uses rbx
    sys_open "/dev/tty", O_RDWR, 0
    .if rax < 0
        eprint "dupes: no terminal to ask for confirmation; add --yes to go ahead without asking\n"
        return 0
    .endif
    mov rbx, rax
    .if qword [plan_lnk] == 0
        fprint rbx, "Delete these %d files? Type yes to go ahead: ", qword [plan_files]
    .elseif qword [plan_del] == 0
        fprint rbx, "Replace these %d files with hard links? Type yes to go ahead: ", qword [plan_files]
    .else
        fprint rbx, "Delete %d files and hard-link %d? Type yes to go ahead: ", qword [plan_del], qword [plan_lnk]
    .endif
    mem_set answer, 0, 16
    sys_read rbx, answer, 15
    sys_close rbx
    .if byte [answer + 3] == 10
        mov byte [answer + 3], 0
    .endif
    str_eq answer, "yes"
endproc

; ---- doing it -----------------------------------------------------------------

; same_as_scan(file) -> rax = 1 if the path is still that file, unchanged
proc same_as_scan, f
    uses rbx
    mov rbx, [f]
    sys_fstatat AT_FDCWD, qword [rbx + File.path], lst, AT_SYMLINK_NOFOLLOW_
    .if rax < 0
        return 0
    .endif
    %macro same 2
        mov rax, [lst + %1]
        .if rax != qword [rbx + %2]
            return 0
        .endif
    %endmacro
    same ST_DEV, File.dev
    same ST_INO, File.ino
    same st_size, File.size
    same ST_MTIME, File.mtime
    same ST_MTIME_NS, File.mtns
    return 1
endproc

; warn(path, reason) - a file is left alone
proc warn, path, why
    eprint "dupes: %s: %s; left alone\n", qword [path], qword [why]
endproc

; finish_current() - count the copy just handled if all its names went
proc finish_current
    mov rax, [cur_file]
    .if rax == 0
        return
    .endif
    .if qword [cur_ok] != 0
        inc qword [done_files]
        mov rcx, [cur_names]
        .if rcx == qword [rax + File.nlink]
            mov rcx, [rax + File.size]
            add [done_bytes], rcx
        .endif
    .else
        inc qword [skipped]
    .endif
    mov qword [cur_file], 0
endproc

; replace_name(name, kept) -> rax = 0 or -errno: name becomes a hard link to
;   kept (via a temporary name in the same folder, then an atomic rename)
proc replace_name, name, kept
    uses rbx
    path_dir tmpdir, qword [name], PATH_MAX
    inc qword [tmp_count]
    sprint tmppath, PATH_MAX, "%s/.dupes-%d-%d.tmp", tmpdir, qword [mypid], qword [tmp_count]
    sys_link qword [kept], tmppath
    .if rax < 0
        return
    .endif
    sys_rename tmppath, qword [name]
    .if rax < 0
        mov rbx, rax
        sys_unlink tmppath
        mov rax, rbx
    .endif
endproc

; act_apply() -> rax = files left alone
proc act_apply
    uses rbx, r12, r13, r14, r15
    sys_getpid
    mov [mypid], rax
    xor ebx, ebx
    .while rbx < qword [groups + Vec.len]
        vec_at groups, rbx
        mov r12, rax
        ; anything to do in this group?
        xor ecx, ecx
        xor r13d, r13d
        .while r13 < qword [r12 + Group.total]
            file_of r12, r13
            .if qword [rax + File.state] != FS_LINK
                .if qword [rax + File.action] != ACT_KEEP
                    inc rcx
                .endif
            .endif
            inc r13
        .endw
        .if rcx == 0
            inc rbx
            .continue
        .endif
        mov r13, rcx                    ; copies to change in this group
        invoke keep_ref, r12
        mov r14, rax                    ; the file kept (the reference)
        .if r14 == 0
            inc rbx                     ; (never: one copy is always kept)
            .continue
        .endif
        invoke same_as_scan, r14
        .if rax == 0
            eprint "dupes: %s changed since the scan; its group is left alone\n", qword [r14 + File.path]
            add [skipped], r13
            inc rbx
            .continue
        .endif
        xor r13d, r13d
        .while r13 < qword [r12 + Group.total]
            file_of r12, r13
            mov r15, rax
            .if qword [r15 + File.state] != FS_LINK
                invoke finish_current
                .if qword [r15 + File.action] == ACT_KEEP
                    inc r13                 ; a kept file (and its names)
                    .continue
                .endif
                mov [cur_file], r15
                mov qword [cur_ok], 0
                invoke names_of, r12, r13
                mov [cur_names], rax
                ; the last checks before anything is changed
                invoke same_as_scan, r15
                .if rax == 0
                    invoke warn, qword [r15 + File.path], why_changed
                    inc r13
                    .continue
                .endif
                invoke same_content, qword [r14 + File.path], qword [r15 + File.path]
                .if rax != 1
                    invoke warn, qword [r15 + File.path], why_differs
                    inc r13
                    .continue
                .endif
                .if qword [r15 + File.action] == ACT_LINK
                    mov rax, [r15 + File.dev]
                    .if rax != qword [r14 + File.dev]
                        invoke warn, qword [r15 + File.path], why_fs
                        inc r13
                        .continue
                    .endif
                .endif
                mov qword [cur_ok], 1
            .endif
            ; a name of the copy being handled (the file itself or a link)
            mov rax, [cur_file]
            .if rax == 0
                inc r13                     ; a name of the kept file
                .continue
            .endif
            .if qword [cur_ok] == 0
                inc r13                     ; this copy is left alone
                .continue
            .endif
            ; the name must still be this same file
            sys_fstatat AT_FDCWD, qword [r15 + File.path], lst, AT_SYMLINK_NOFOLLOW_
            mov rcx, [cur_file]
            mov rdx, [lst + ST_INO]
            .if rax < 0
                mov qword [cur_ok], 0
                invoke warn, qword [r15 + File.path], why_changed
            .elseif rdx != qword [rcx + File.ino]
                mov qword [cur_ok], 0
                invoke warn, qword [r15 + File.path], why_changed
            .else
                mov rax, [cur_file]
                .if qword [rax + File.action] == ACT_DELETE
                    sys_unlink qword [r15 + File.path]
                .else
                    invoke replace_name, qword [r15 + File.path], qword [r14 + File.path]
                .endif
                .if rax < 0
                    mov [cur_ok], rax
                    eprint "dupes: %s: ", qword [r15 + File.path]
                    mov rax, [cur_ok]
                    eprint_errno
                    eprint_lit "; left alone", 10
                    mov qword [cur_ok], 0
                .else
                    inc qword [done_names]
                .endif
            .endif
            inc r13
        .endw
        invoke finish_current
        inc rbx
    .endw
    invoke human2, qword [done_bytes], sizebuf
    .if qword [plan_lnk] == 0
        print "Deleted %d files (%d names), freed %s.\n", qword [done_files], qword [done_names], sizebuf
    .elseif qword [plan_del] == 0
        print "Replaced %d files with hard links (%d names), freed %s.\n", qword [done_files], qword [done_names], sizebuf
    .else
        print "Deleted or hard-linked %d files (%d names), freed %s.\n", qword [done_files], qword [done_names], sizebuf
    .endif
    .if qword [skipped] != 0
        print "%d files were left alone: see the messages above.\n", qword [skipped]
    .endif
    mov rax, [skipped]
endproc

section .rodata
cstr why_changed, "changed since the scan"
cstr why_differs, "its contents differ from the copy kept now"
cstr why_fs, "on another file system than the copy kept (no hard link possible)"
