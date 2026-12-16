; =============================================================================
;  lib/pwalk.asm - dir_walk_parallel: walk a directory tree on several
;                  threads                                         (nasmkit)
; =============================================================================
;  nk_dir_walk_parallel(path, callback, context, threads)
;      -> rax = 0 (all walked) / 1 (stopped by the callback), rdx = errors
;  Every directory still to read is an item in an NkQueue; each worker pops
;  one, reports what is in it, and pushes its subdirectories. The queue
;  ends when no directory is waiting and none is being read.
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
endstruc

; one directory still to read (on the heap)
struc Item
  .depth: resq 1        ; the directory's own depth
  .len:   resq 1        ; length of its path
  .path:                ; the path, NUL-terminated
endstruc

section .text
global nk_dir_walk_parallel

nk_dir_walk_parallel:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, PWalk_size + STAT_SIZE
    and rsp, -16
    mov rbx, rsp
    mov [rbx + PWalk.cb], rsi
    mov [rbx + PWalk.ctx], rdx
    xor eax, eax
    mov [rbx + PWalk.err], rax
    mov [rbx + PWalk.stop], rax
    mov r12, rdi                        ; path
    mov r14, rcx                        ; threads
    lea rdi, [rbx + PWalk.q]
    call nk_queue_init
    mov rdi, r12
    call nk_strlen
    mov r13, rax
    cmp rax, PATH_MAX
    jb .fits
    mov rdx, -ENAMETOOLONG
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
    mov rdx, rax
.root_error:
    mov rdi, rbx
    mov rsi, r12
    xor ecx, ecx
    call pw_cb
    jmp .done
.stat_ok:
    mov edx, [rbx + PWalk_size + st_mode]
    shr edx, 12
    and edx, 15
    push rdx
    push rdx
    mov rdi, rbx
    mov rsi, r12
    xor ecx, ecx
    call pw_cb
    pop rdx
    pop rdx
    cmp edx, DT_DIR
    jne .done
    cmp rax, WALK_SKIP
    je .done
    cmp qword [rbx + PWalk.stop], 0
    jne .done
    mov rdi, r12
    mov rsi, r13
    xor edx, edx
    call new_item
    test rax, rax
    jnz .push
    mov rdx, -ENOMEM
    jmp .root_error
.push:
    mov r13, rax                        ; the item (the length is not needed now)
    mov rsi, rax
    lea rdi, [rbx + PWalk.q]
    call nk_queue_push                  ; allocates the ring: can fail
    test rax, rax
    jz .pushed
    mov rdi, r13
    call nk_mem_free
    mov rdx, -ENOMEM
    jmp .root_error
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
    lea rsp, [rbp - 32]
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; new_item(path, len, depth) -> rax = Item, or 0
new_item:
    push rdi
    push rsi
    push rdx
    lea rdi, [rsi + Item_size + 1]
    call nk_mem_alloc
    pop rdx
    pop rcx                             ; len
    pop rsi                             ; path
    test rax, rax
    jz .ret
    mov [rax + Item.depth], rdx
    mov [rax + Item.len], rcx
    lea rdi, [rax + Item.path]
    inc rcx                             ; with the NUL
    rep movsb
.ret:
    ret

; pw_cb(state, path, type, depth) -> rax = what the callback returned.
; Counts errors (type < 0), notes WALK_STOP, calls with rsp 16-aligned.
pw_cb:
    push rbx
    push rbp
    mov rbp, rsp
    and rsp, -16
    mov rbx, rdi
    test rdx, rdx
    jns .call
    lock inc qword [rbx + PWalk.err]
.call:
    mov rdi, rsi
    mov rsi, rdx
    mov rdx, rcx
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

; pw_work(index, state): read directories until the queue is finished
%define NAME  rsp
%define TYPE  rsp + 8
%define BUF   rsp + 16
pw_work:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, PATH_MAX + 24
    mov rbx, rsi                        ; state
    lea r15, [BUF]                      ; this thread's path buffer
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
    mov [TYPE], rdx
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
    mov rdi, rcx
    mov rsi, [NAME]
    lea rcx, [rax + 1]
    rep movsb
    sub rbp, r15                        ; its length
    mov rdi, rbx
    mov rsi, r15
    mov rdx, [TYPE]
    mov rcx, [r12 + Item.depth]
    inc rcx
    call pw_cb
    cmp qword [TYPE], DT_DIR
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
    call new_item
    test rax, rax
    jz .no_room
    mov rsi, rax
    lea rdi, [rbx + PWalk.q]
    push rax
    push rax
    call nk_queue_push
    pop rdi
    pop rdi
    test rax, rax
    jz .next_entry
    call nk_mem_free                    ; the queue could not grow
.no_room:
    mov rdx, -ENOMEM
.report_entry:
    mov rdi, rbx
    mov rsi, r15
    mov rcx, [r12 + Item.depth]
    inc rcx
    call pw_cb
    jmp .next_entry
.close:
    mov rdi, [r14 + NkDir.fd]
    mov eax, SYS_close
    syscall
.item_done:
    mov rdi, r12
    call nk_mem_free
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
    add rsp, PATH_MAX + 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
; report error rdx for this directory (its path, its own depth)
.report_dir:
    mov rdi, rbx
    mov rsi, r15
    mov rcx, [r12 + Item.depth]
    jmp pw_cb
