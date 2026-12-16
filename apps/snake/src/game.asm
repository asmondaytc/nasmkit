; game.asm - snake rules: movement, growth, collisions, food, autopilot
;
; The body is a ring buffer of cells (seg_x/seg_y): the head is at index
; [head], the segment behind it at head-1, and so on (modulo MAX_LEN).
; occ[] marks occupied cells so a collision check is one lookup.

%include "proc.inc"
%include "random.inc"
%include "str.inc"
%include "snake.inc"

section .data
interval: dq 140.0                  ; ms per step; shrinks as the snake eats
speedup:  dq 0.97
fastest:  dq 55.0
dx_tab:   dq 0, 1, 0, -1            ; per direction: up right down left
dy_tab:   dq -1, 0, 1, 0

section .bss
seg_x:  resb MAX_LEN
seg_y:  resb MAX_LEN
occ:    resb MAX_LEN                ; 1 = a segment is on this cell
head:   resq 1
len:    resq 1
dir:    resq 1
queue:  resq 2                      ; turns waiting for the next steps
queued: resq 1
food_x: resq 1
food_y: resq 1
score:  resq 1
state:  resq 1

section .text

; segment index i (0 = head) -> ring position in rax
proc ring_pos, i
    mov rax, [head]
    sub rax, [i]
    .if rax < 0
        add rax, MAX_LEN
    .endif
endproc

; game_segment(i) -> rax = x, rdx = y
proc game_segment, i
    invoke ring_pos, qword [i]
    movzx edx, byte [seg_y + rax]
    movzx eax, byte [seg_x + rax]
endproc

; place_food() - pick uniformly among the free cells
proc place_food
    uses rbx, r12
    mov rax, MAX_LEN
    sub rax, [len]
    .if rax == 0
        return 0                    ; the board is full
    .endif
    rand_range rax                  ; which free cell: 0 .. free-1
    mov r12, rax
    xor ebx, ebx
    .while 1
        .if byte [occ + rbx] == 0
            .break r12 == 0
            dec r12
        .endif
        inc rbx
    .endw
    mov rax, rbx                    ; cell -> x, y
    xor edx, edx
    mov ecx, GRID_W
    div rcx
    mov [food_y], rax
    mov [food_x], rdx
endproc

proc game_reset
    mem_set occ, 0, MAX_LEN
    mov qword [len], 3
    mov qword [head], 2
    mov qword [dir], DIR_RIGHT
    mov qword [queued], 0
    mov qword [score], 0
    mov rax, 140
    cvtsi2sd xmm0, rax
    movsd [interval], xmm0
    ; three segments in the middle, head on the right
    mov byte [seg_x + 0], GRID_W / 2 - 2
    mov byte [seg_x + 1], GRID_W / 2 - 1
    mov byte [seg_x + 2], GRID_W / 2
    mov byte [seg_y + 0], GRID_H / 2
    mov byte [seg_y + 1], GRID_H / 2
    mov byte [seg_y + 2], GRID_H / 2
    mov byte [occ + GRID_H / 2 * GRID_W + GRID_W / 2 - 2], 1
    mov byte [occ + GRID_H / 2 * GRID_W + GRID_W / 2 - 1], 1
    mov byte [occ + GRID_H / 2 * GRID_W + GRID_W / 2], 1
    invoke place_food
    mov qword [state], ST_PLAY
endproc

; game_turn(d) - queue a turn; a U-turn or a repeat of the last direction
; is ignored. Two turns can wait, so quick key presses are not lost.
proc game_turn, d
    mov rax, [dir]
    mov rcx, [queued]
    .if rcx > 0
        mov rax, [queue + rcx*8 - 8]    ; compare with the last queued turn
    .endif
    mov rdx, [d]
    .if rdx == rax
        return 0                        ; same direction
    .endif
    xor rax, 2                          ; the opposite direction
    .if rdx == rax || rcx >= 2
        return 0                        ; U-turn, or the queue is full
    .endif
    mov [queue + rcx*8], rdx
    inc qword [queued]
endproc

; game_step() -> rax = 1 if the snake ate, else 0; sets state = ST_OVER
; when it hits a wall or itself
proc game_step
    uses rbx, r12, r13, r14
    .if qword [queued] > 0              ; take the next queued turn
        mov rax, [queue]
        mov [dir], rax
        mov rax, [queue + 8]
        mov [queue], rax
        dec qword [queued]
    .endif
    ; new head position
    invoke game_segment, 0
    mov rcx, [dir]
    add rax, [dx_tab + rcx*8]
    add rdx, [dy_tab + rcx*8]
    .if rax u>= GRID_W || rdx u>= GRID_H    ; (u>= also catches -1)
        mov qword [state], ST_OVER
        return 0
    .endif
    mov r12, rax                        ; new x
    mov r13, rdx                        ; new y
    imul r14, r13, GRID_W
    add r14, r12                        ; new cell index
    xor ebx, ebx                        ; ate?
    .if r12 == [food_x] && r13 == [food_y]
        mov ebx, 1
    .endif
    .if rbx == 0                        ; the tail moves away first
        mov rax, [len]
        dec rax
        invoke game_segment, rax
        imul rdx, rdx, GRID_W
        add rax, rdx
        mov byte [occ + rax], 0
    .endif
    .if byte [occ + r14] != 0           ; ran into itself
        mov qword [state], ST_OVER
        return 0
    .endif
    mov byte [occ + r14], 1
    mov rax, [head]
    inc rax
    .if rax == MAX_LEN
        xor eax, eax
    .endif
    mov [head], rax
    mov [seg_x + rax], r12b
    mov [seg_y + rax], r13b
    .if rbx
        inc qword [len]
        inc qword [score]
        movsd xmm0, [interval]          ; speed up, down to a limit
        mulsd xmm0, [speedup]
        .if xmm0 f< qword [fastest]
            movsd xmm0, [fastest]
        .endif
        movsd [interval], xmm0
        .if qword [len] == MAX_LEN
            mov qword [state], ST_OVER  ; the board is full: a perfect game
        .else
            invoke place_food
        .endif
    .endif
    return rbx
endproc

; safe(x, y) -> rax = 1 if moving the head to (x, y) does not crash now
proc safe, x, y
    mov rax, [x]
    mov rdx, [y]
    .if rax u>= GRID_W || rdx u>= GRID_H
        return 0
    .endif
    imul rdx, rdx, GRID_W
    add rax, rdx
    .if byte [occ + rax] != 0
        return 0
    .endif
    return 1
endproc

; game_autopilot() -> rax = direction: of the three possible moves, the
; safe one that gets closest to the food (greedy, not perfect)
proc game_autopilot
    uses rbx, r12, r13, r14, r15
    local best_dir, best_dist, hx, hy
    invoke game_segment, 0
    mov [hx], rax
    mov [hy], rdx
    mov rax, [dir]
    mov [best_dir], rax                 ; nothing safe: keep going
    mov qword [best_dist], 1 << 30
    xor ebx, ebx                        ; candidate direction 0..3
    .while rbx < 4
        mov rax, [dir]
        xor rax, 2                      ; the U-turn direction: never
        .if rbx != rax
            mov r12, [hx]
            add r12, [dx_tab + rbx*8]
            mov r13, [hy]
            add r13, [dy_tab + rbx*8]
            invoke safe, r12, r13
            .if rax
                mov r14, r12            ; distance = |dx| + |dy|
                sub r14, [food_x]
                mov rax, r14
                neg rax
                cmovns r14, rax
                mov r15, r13
                sub r15, [food_y]
                mov rax, r15
                neg rax
                cmovns r15, rax
                add r14, r15
                .if r14 < [best_dist]
                    mov [best_dist], r14
                    mov [best_dir], rbx
                .endif
            .endif
        .endif
        inc rbx
    .endw
    return [best_dir]
endproc
