; =============================================================================
;  lib/pwalk.asm - dir_walk_parallel: walk a directory tree on several
;                  threads                                         (nasmkit)
; =============================================================================
;  nk_dir_walk_parallel(path, callback, context, threads)
;  nk_dir_walk_parallel_ex(path, callback, context, threads, flags)
;      -> rax = 0 (all walked) / 1 (stopped by the callback), rdx = errors
;  Every directory still to read is an item in an NkQueue; each worker pops
;  one, reports what is in it, and pushes its subdirectories. The queue
;  ends when no directory is waiting and none is being read.
;  An item carries the data its directory's call stored (NkWalkEntry.data)
;  to the calls of its entries; it is written before the item is queued,
;  and the queue's lock makes it visible to the thread that pops it.
;  WALK_POST: an item also counts what still has to finish below it
;  (itself being read + its queued subdirectories); the call that brings
;  the count to 0 makes the directory's after call, frees it and counts
;  its parent down in turn.
;  System V ABI: rbx, rbp, r12-r15 preserved.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "dir.inc"
%include "thread.inc"

extern nk_mem_alloc, nk_mem_free, nk_strlen, nk_dir_next
extern nk_queue_init, nk_queue_push, nk_queue_pop, nk_queue_done
extern nk_queue_close, nk_queue_free, nk_cpu_count, nk_parallel_for

%define OPEN_DIR_FLAGS  (O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)

; the shared state, on the caller's stack
struc PWalk
  .q:     resb NkQueue_size
  .cb:    resq 1
  .ctx:   resq 1
  .err:   resq 1        ; errors reported (all threads)
  .stop:  resq 1        ; 1 once a callback said WALK_STOP
  .flags: resq 1        ; WALK_POST
endstruc

; one directory still to read (on the heap)
struc Item
  .depth:   resq 1      ; the directory's own depth
  .len:     resq 1      ; length of its path
  .data:    resq 1      ; what its call stored: .parent of its entries
  .pdata:   resq 1      ; its parent's data (its own .parent)
  .up:      resq 1      ; WALK_POST: the parent's item (0 for the top)
  .pending: resq 1      ; WALK_POST: 1 while it is read + subdirectories
                        ; not finished
  .path:                ; the path, NUL-terminated
endstruc

section .text
global nk_dir_walk_parallel, nk_dir_walk_parallel_ex

nk_dir_walk_parallel:
    xor r8d, r8d
nk_dir_walk_parallel_ex:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, PWalk_size + STAT_SIZE + NkWalkEntry_size
    and rsp, -16
    mov rbx, rsp
    mov [rbx + PWalk.cb], rsi
    mov [rbx + PWalk.ctx], rdx
    mov [rbx + PWalk.flags], r8
    xor eax, eax
    mov [rbx + PWalk.err], rax
    mov [rbx + PWalk.stop], rax
    mov r12, rdi                        ; path
    mov r14, rcx                        ; threads
    lea r15, [rbx + PWalk_size + STAT_SIZE] ; the top's entry
    mov rdi, r15
    mov ecx, NkWalkEntry_size / 8
    rep stosq
    mov [r15 + NkWalkEntry.path], r12
    mov [r15 + NkWalkEntry.name], r12
    mov qword [r15 + NkWalkEntry.dirfd], AT_FDCWD
    lea rdi, [rbx + PWalk.q]
    call nk_queue_init
    mov rdi, r12
    call nk_strlen
    mov r13, rax
    cmp rax, PATH_MAX
    jb .fits
    mov rax, -ENAMETOOLONG
    jmp .root_error
.fits:
    mov rdi, AT_FDCWD                   ; the start point: not followed
    mov rsi, r12
    lea rdx, [rbx + PWalk_size]
    mov r10d, AT_SYMLINK_NOFOLLOW
    mov eax, SYS_newfstatat
    syscall
    test rax, rax
    jns .stat_ok
.root_error:
    mov [r15 + NkWalkEntry.type], rax
    mov rdi, rbx
    mov rsi, r15
    call pw_cb
    jmp .done
.stat_ok:
    mov eax, [rbx + PWalk_size + st_mode]
    shr eax, 12
    and eax, 15
    mov [r15 + NkWalkEntry.type], rax
    mov rdi, rbx
    mov rsi, r15
    call pw_cb
    cmp qword [r15 + NkWalkEntry.type], DT_DIR
    jne .done
    cmp rax, WALK_SKIP
    je .done
    cmp qword [rbx + PWalk.stop], 0
    jne .done
    mov rdi, r12
    mov rsi, r13
    xor edx, edx
    mov rcx, [r15 + NkWalkEntry.data]
    xor r8d, r8d
    xor r9d, r9d
    call new_item
    test rax, rax
    jz .root_nomem
    mov r13, rax                        ; the item (the length is not needed now)
    mov rsi, rax
    lea rdi, [rbx + PWalk.q]
    call nk_queue_push                  ; allocates the ring: can fail
    test rax, rax
    jz .pushed
    mov rdi, r13
    call nk_mem_free
.root_nomem:
    mov qword [r15 + NkWalkEntry.type], -ENOMEM
    mov rdi, rbx
    mov rsi, r15
    call pw_cb
    mov rdi, rbx
    mov rsi, r15
    call pw_after
    jmp .done
.pushed:
    lea rdi, [rbx + PWalk.q]
    call nk_queue_close
    test r14, r14
    jg .threads
    call nk_cpu_count
    mov r14, rax
.threads:
    mov rdi, r14                        ; one call of pw_work per thread
    lea rsi, [pw_work]
    mov rdx, rbx
    mov rcx, r14
    call nk_parallel_for
.done:
    lea rdi, [rbx + PWalk.q]
    call nk_queue_free
    mov rax, [rbx + PWalk.stop]
    mov rdx, [rbx + PWalk.err]
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; new_item(path, len, depth, data, pdata, up) -> rax = Item, or 0
new_item:
    push rdi
    push rsi
    push rdx
    push rcx
    push r8
    push r9
    sub rsp, 8
    lea rdi, [rsi + Item_size + 1]
    call nk_mem_alloc
    add rsp, 8
    pop r9
    pop r8
    pop r11                             ; data
    pop rdx                             ; depth
    pop rcx                             ; len
    pop rsi                             ; path
    test rax, rax
    jz .ret
    mov [rax + Item.depth], rdx
    mov [rax + Item.len], rcx
    mov [rax + Item.data], r11
    mov [rax + Item.pdata], r8
    mov [rax + Item.up], r9
    mov qword [rax + Item.pending], 1
    lea rdi, [rax + Item.path]
    inc rcx                             ; with the NUL
    rep movsb
.ret:
    ret

; pw_cb(state, entry) -> rax = what the callback returned.
; Counts errors (type < 0), notes WALK_STOP, calls with rsp 16-aligned.
pw_cb:
    push rbx
    push rbp
    mov rbp, rsp
    and rsp, -16
    mov rbx, rdi
    mov r8, rsi                         ; 5th argument: the entry
    mov rsi, [r8 + NkWalkEntry.type]
    test rsi, rsi
    jns .call
    lock inc qword [rbx + PWalk.err]
.call:
    mov rdi, [r8 + NkWalkEntry.path]
    mov rdx, [r8 + NkWalkEntry.depth]
    mov rcx, [rbx + PWalk.ctx]
    call [rbx + PWalk.cb]
    cmp rax, WALK_STOP
    jne .ret
    mov qword [rbx + PWalk.stop], 1
.ret:
    mov rsp, rbp
    pop rbp
    pop rbx
    ret

; pw_after(state, entry): the after call of a directory that was not
; queued (WALK_POST, not stopped)
pw_after:
    test qword [rdi + PWalk.flags], WALK_POST
    jz .ret
    cmp qword [rdi + PWalk.stop], 0
    jne .ret
    mov qword [rsi + NkWalkEntry.type], DT_DIR
    mov qword [rsi + NkWalkEntry.after], 1
    jmp pw_cb
.ret:
    ret

; pw_finish(state, item): one thing below ITEM (or its reading) is done.
; The last one makes its after call, frees it and goes up.
pw_finish:
    push rbx
    push r12
    push r13
    sub rsp, NkWalkEntry_size
    mov rbx, rdi
    mov r12, rsi
.up:
    mov rax, -1
    lock xadd [r12 + Item.pending], rax
    cmp rax, 1
    jne .ret                            ; something else is still running
    cmp qword [rbx + PWalk.stop], 0
    jne .free
    lea rax, [r12 + Item.path]          ; its parent is closed by now: the
    mov [rsp + NkWalkEntry.path], rax   ; whole path, from the cwd
    mov [rsp + NkWalkEntry.name], rax
    mov qword [rsp + NkWalkEntry.dirfd], AT_FDCWD
    mov rax, [r12 + Item.depth]
    mov [rsp + NkWalkEntry.depth], rax
    mov qword [rsp + NkWalkEntry.type], DT_DIR
    mov rax, [r12 + Item.pdata]
    mov [rsp + NkWalkEntry.parent], rax
    mov rax, [r12 + Item.data]
    mov [rsp + NkWalkEntry.data], rax
    mov qword [rsp + NkWalkEntry.after], 1
    mov rdi, rbx
    mov rsi, rsp
    call pw_cb
.free:
    mov r13, [r12 + Item.up]
    mov rdi, r12
    call nk_mem_free
    mov r12, r13
    test r12, r12
    jnz .up
.ret:
    add rsp, NkWalkEntry_size
    pop r13
    pop r12
    pop rbx
    ret

; pw_work(index, state): read directories until the queue is finished
; The frame: the entries' NkWalkEntry (CE), the directory's own (DE) for
; its errors, the current name, then the path buffer; addressed from r15
; (the buffer), so the local subroutine .report_dir can use them too.
%define CE    r15 - 136
%define DE    r15 - 72
%define NAME  r15 - 8
pw_work:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, PATH_MAX + 136 + 8
    mov rbx, rsi                        ; state
    lea r15, [rsp + 136]                ; this thread's path buffer
    mov edi, NkDir_size                 ; and its directory reader
    call nk_mem_alloc
    mov r14, rax
.next_dir:
    lea rdi, [rbx + PWalk.q]
    call nk_queue_pop
    test rax, rax
    jz .finished
    mov r12, rax                        ; the item
    cmp qword [rbx + PWalk.stop], 0
    jne .item_done                      ; stopped: just drain the queue
    mov r13, [r12 + Item.len]
    lea rsi, [r12 + Item.path]
    mov rdi, r15
    lea rcx, [r13 + 1]
    rep movsb
    mov [DE + NkWalkEntry.path], r15    ; the directory's entry, for errors
    mov [DE + NkWalkEntry.name], r15
    mov qword [DE + NkWalkEntry.dirfd], AT_FDCWD
    mov rax, [r12 + Item.depth]
    mov [DE + NkWalkEntry.depth], rax
    inc rax
    mov [CE + NkWalkEntry.depth], rax
    mov rax, [r12 + Item.pdata]
    mov [DE + NkWalkEntry.parent], rax
    mov rax, [r12 + Item.data]
    mov [DE + NkWalkEntry.data], rax
    mov [CE + NkWalkEntry.parent], rax
    mov qword [DE + NkWalkEntry.after], 0
    mov [CE + NkWalkEntry.path], r15
    test r14, r14
    jnz .open
    mov rdx, -ENOMEM
    call .report_dir
    jmp .item_done
.open:
    mov rdi, AT_FDCWD
    mov rsi, r15
    mov edx, OPEN_DIR_FLAGS
    mov eax, SYS_openat
    syscall
    test rax, rax
    jns .opened
    mov rdx, rax
    call .report_dir
    jmp .item_done
.opened:
    mov [r14 + NkDir.fd], rax
    mov [CE + NkWalkEntry.dirfd], rax
    xor eax, eax
    mov [r14 + NkDir.pos], rax
    mov [r14 + NkDir.len], rax
.next_entry:
    mov byte [r15 + r13], 0             ; back to this directory's path
    cmp qword [rbx + PWalk.stop], 0
    jne .close
    mov rdi, r14
    call nk_dir_next
    test rax, rax
    jz .close
    jns .entry
    mov rdx, rax                        ; reading failed
    call .report_dir
    jmp .close
.entry:
    mov [NAME], rax
    mov [CE + NkWalkEntry.type], rdx
    mov rdi, rax
    call nk_strlen
    lea rcx, [r15 + r13]                ; where the name goes
    test r13, r13
    jz .no_slash
    cmp byte [rcx - 1], '/'
    je .no_slash
    mov byte [rcx], '/'
    inc rcx
.no_slash:
    lea rdx, [rcx + rax]                ; where its NUL goes
    lea rsi, [r15 + PATH_MAX - 1]
    cmp rdx, rsi
    jbe .room
    mov byte [r15 + r13], 0
    mov rdx, -ENAMETOOLONG
    call .report_dir
    jmp .next_entry
.room:
    mov rbp, rdx                        ; end of the new path
    mov [CE + NkWalkEntry.name], rcx
    mov rdi, rcx
    mov rsi, [NAME]
    lea rcx, [rax + 1]
    rep movsb
    sub rbp, r15                        ; its length
    xor eax, eax
    mov [CE + NkWalkEntry.data], rax
    mov [CE + NkWalkEntry.after], rax
    mov rdi, rbx
    lea rsi, [CE]
    call pw_cb
    cmp qword [CE + NkWalkEntry.type], DT_DIR
    jne .next_entry
    cmp rax, WALK_SKIP
    je .next_entry
    cmp qword [rbx + PWalk.stop], 0
    jne .close
    mov rdx, [r12 + Item.depth]
    inc rdx
    cmp rdx, NK_WALK_MAX_DEPTH
    jb .queue_it
    mov rdx, -ELOOP
    jmp .report_entry
.queue_it:
    mov rdi, r15
    mov rsi, rbp
    mov rcx, [CE + NkWalkEntry.data]    ; stored before it is queued
    mov r8, [r12 + Item.data]
    mov r9, r12
    call new_item
    test rax, rax
    jz .no_room
    test qword [rbx + PWalk.flags], WALK_POST
    jz .push
    lock inc qword [r12 + Item.pending] ; before it can finish
.push:
    mov rsi, rax
    lea rdi, [rbx + PWalk.q]
    push rax
    push rax
    call nk_queue_push
    pop rdi
    pop rdi
    test rax, rax
    jz .next_entry
    test qword [rbx + PWalk.flags], WALK_POST
    jz .free_new
    lock dec qword [r12 + Item.pending] ; (never 0: this reading holds one)
.free_new:
    call nk_mem_free                    ; the queue could not grow
.no_room:
    mov rdx, -ENOMEM
.report_entry:                          ; that subdirectory is left out
    mov [CE + NkWalkEntry.type], rdx
    mov rdi, rbx
    lea rsi, [CE]
    call pw_cb
    mov rdi, rbx
    lea rsi, [CE]
    call pw_after
    jmp .next_entry
.close:
    mov rdi, [r14 + NkDir.fd]
    mov eax, SYS_close
    syscall
.item_done:
    mov rdi, rbx
    mov rsi, r12
    test qword [rbx + PWalk.flags], WALK_POST
    jz .free_item
    call pw_finish
    jmp .done_item
.free_item:
    mov rdi, r12
    call nk_mem_free
.done_item:
    lea rdi, [rbx + PWalk.q]
    call nk_queue_done
    jmp .next_dir
.finished:
    test r14, r14
    jz .ret
    mov rdi, r14
    call nk_mem_free
.ret:
    xor eax, eax
    add rsp, PATH_MAX + 136 + 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
; report error rdx for this directory (its own entry, its path)
.report_dir:
    mov [DE + NkWalkEntry.type], rdx
    mov rdi, rbx
    lea rsi, [DE]
    jmp pw_cb
