; game.asm - breakout rules and physics
;
; The ball's position and velocity are doubles; one step moves it by its
; velocity, then handles walls, the paddle, bricks and the bottom edge.
; Speeds stay below half a brick's height per step, so the ball cannot
; skip through a brick.

%include "proc.inc"
%include "random.inc"
%include "str.inc"
%include "breakout.inc"

section .data
ball_x:    dq 0.0
ball_y:    dq 0.0
ball_vx:   dq 0.0
ball_vy:   dq 0.0
paddle_x:  dq 400.0
speed:     dq 0.0                       ; pixels per step
row_points: dq 7, 7, 5, 5, 3, 1

f_zero:    dq 0.0
f_half:    dq 0.5
f_r:       dq 6.0                       ; BALL_R
f_w_r:     dq 794.0                     ; WIN_W - BALL_R
f_h:       dq 600.0                     ; WIN_H
f_pad_top: dq 550.0                     ; PADDLE_Y - BALL_R
f_pad_half: dq 50.0                     ; PADDLE_W / 2
f_pad_min: dq 50.0                      ; paddle centre limits
f_pad_max: dq 750.0
f_speed0:  dq 4.5                       ; first level
f_speedup: dq 0.6                       ; per level
f_speedmax: dq 9.0                      ; < BRICK_H / 2
f_angle:   dq 0.85                      ; max |vx| / speed at the paddle edge
f_serve:   dq 0.5                       ; serve angle spread
f_auto:    dq 7.0                       ; autopilot paddle speed
f_one:     dq 1.0
f_mone:    dq -1.0
f_jitter:  dq 0.04                      ; random part of a paddle bounce
f_aimspread: dq 70.0
aim:       dq 0.0

section .bss
bricks:      resb ROWS * COLS
bricks_left: resq 1
score:       resq 1
lives:       resq 1
level:       resq 1
state:       resq 1
expected:    resq 1                     ; for game_check: score from bricks
paddle_hits: resq 1
wall_hits:   resq 1                     ; event counters, for sound effects
brick_hits:  resq 1
brick_row:   resq 1                     ; row of the last brick hit
aim_hits:    resq 1
rel_tmp:     resq 1

section .text

; build_level() - the layout depends on the level: 1 full wall,
; 2 checkerboard, 3 pyramid, then again (faster each time)
proc build_level
    uses rbx, r12
    mov qword [bricks_left], 0
    mov rax, [level]
    dec rax
    xor edx, edx
    mov ecx, 3
    div rcx
    mov r12, rdx                        ; pattern 0, 1, 2
    xor ebx, ebx                        ; cell
    .while rbx < ROWS * COLS
        mov rax, rbx
        xor edx, edx
        mov ecx, COLS
        div rcx                         ; rax = row, rdx = column
        mov ecx, 1                      ; present?
        .if r12 == 1
            add rax, rdx                ; checkerboard
            and eax, 1
            mov ecx, eax
            xor ecx, 1
        .elseif r12 == 2
            ; pyramid: row r spans columns r .. COLS-1-r
            mov rcx, rax
            xor r8d, r8d
            .if rdx >= rcx
                mov r9, COLS - 1
                sub r9, rcx
                .if rdx <= r9
                    mov r8d, 1
                .endif
            .endif
            mov ecx, r8d
        .endif
        mov [bricks + rbx], cl
        add [bricks_left], rcx
        inc rbx
    .endw
endproc

; serve() - the ball waits on the paddle
proc serve
    mov qword [state], ST_SERVE
    movsd xmm0, [paddle_x]
    movsd [ball_x], xmm0
    movsd xmm0, [f_pad_top]
    movsd [ball_y], xmm0
    xorpd xmm0, xmm0
    movsd [ball_vx], xmm0
    movsd [ball_vy], xmm0
endproc

proc game_new
    mov qword [score], 0
    mov qword [expected], 0
    mov qword [lives], 3
    mov qword [level], 1
    movsd xmm0, [f_speed0]
    movsd [speed], xmm0
    invoke build_level
    invoke serve
endproc

; set_velocity(rel) - rel (double bits) in -1..1: share of the speed that
; goes sideways; the rest goes up, so the speed stays the same:
;   vx = speed * rel * 0.85,  vy = -sqrt(speed^2 - vx^2)
proc set_velocity, rel
    movq xmm0, [rel]
    mulsd xmm0, [f_angle]
    mulsd xmm0, [speed]
    movsd [ball_vx], xmm0
    mulsd xmm0, xmm0
    movsd xmm1, [speed]
    mulsd xmm1, xmm1
    subsd xmm1, xmm0
    sqrtsd xmm1, xmm1
    xorpd xmm0, xmm0
    subsd xmm0, xmm1
    movsd [ball_vy], xmm0
endproc

proc game_launch
    .if qword [state] != ST_SERVE
        return 0
    .endif
    rand_double                         ; xmm0 in [0, 1)
    subsd xmm0, [f_half]
    mulsd xmm0, [f_serve]               ; a small random angle
    movq rax, xmm0
    invoke set_velocity, rax
    mov qword [state], ST_PLAY
endproc

; paddle_clamp() - keep the paddle on screen; a served ball follows it
proc paddle_clamp
    movsd xmm0, [paddle_x]
    .if xmm0 f< qword [f_pad_min]
        movsd xmm0, [f_pad_min]
    .elseif xmm0 f> qword [f_pad_max]
        movsd xmm0, [f_pad_max]
    .endif
    movsd [paddle_x], xmm0
    .if qword [state] == ST_SERVE
        movsd [ball_x], xmm0
    .endif
endproc

proc game_paddle_to, x
    .if qword [state] == ST_PAUSE || qword [state] == ST_OVER
        return 0
    .endif
    movq xmm0, [x]
    movsd [paddle_x], xmm0
    invoke paddle_clamp
endproc

proc game_paddle_by, delta
    .if qword [state] == ST_PAUSE || qword [state] == ST_OVER
        return 0
    .endif
    movsd xmm0, [paddle_x]
    addsd xmm0, [delta]
    movsd [paddle_x], xmm0
    invoke paddle_clamp
endproc

; game_autopilot() - move the paddle towards the ball (and serve); after
; every hit it picks a new spot of the paddle to meet the ball with, so the
; ball goes off at different angles
proc game_autopilot
    mov rax, [paddle_hits]
    .if rax != [aim_hits]
        mov [aim_hits], rax
        rand_double
        subsd xmm0, [f_half]
        mulsd xmm0, [f_aimspread]       ; -35 .. 35 pixels
        movsd [aim], xmm0
    .endif
    movsd xmm0, [ball_x]
    subsd xmm0, [aim]
    subsd xmm0, [paddle_x]              ; distance
    movsd xmm1, [f_auto]
    .if xmm0 f> xmm1
        movsd xmm0, xmm1
    .endif
    xorpd xmm2, xmm2
    subsd xmm2, xmm1                    ; -max
    .if xmm0 f< xmm2
        movsd xmm0, xmm2
    .endif
    movq rax, xmm0
    invoke game_paddle_by, rax
    .if qword [state] == ST_SERVE
        invoke game_launch
    .endif
endproc

; hit_bricks() - if the ball overlaps a brick: remove it, score, bounce on
; the axis with the smaller overlap (every brick it overlaps breaks).
proc hit_bricks
    uses rbx, r12, r13, r14
    local hits, hit_col, hit_row
    mov qword [hits], 0
    ; the columns and rows the ball's box touches
    movsd xmm0, [ball_x]
    cvttsd2si r12, xmm0                 ; centre x, y as integers
    movsd xmm0, [ball_y]
    cvttsd2si r13, xmm0
    xor ebx, ebx                        ; corner 0..3
    .while rbx < 4
        mov rax, r12
        mov rdx, r13
        test bl, 1
        .if zero
            sub rax, BALL_R
        .else
            add rax, BALL_R
        .endif
        test bl, 2
        .if zero
            sub rdx, BALL_R
        .else
            add rdx, BALL_R
        .endif
        ; corner (rax, rdx) -> brick column/row, if inside a brick (not a gap)
        sub rax, BRICKS_X
        sub rdx, BRICKS_Y
        .if rax >= 0 && rdx >= 0
            mov r8, rdx
            xor edx, edx
            mov ecx, BRICK_W + GAP
            div rcx                     ; rax = column, rdx = x inside the slot
            mov r9, rax
            mov r10, rdx
            mov rax, r8
            xor edx, edx
            mov ecx, BRICK_H + GAP
            div rcx                     ; rax = row, rdx = y inside the slot
            .if r9 < COLS && rax < ROWS && r10 < BRICK_W && rdx < BRICK_H
                imul rcx, rax, COLS
                add rcx, r9
                .if byte [bricks + rcx] != 0
                    ; break it (a ball at the seam of two bricks breaks both)
                    mov byte [bricks + rcx], 0
                    dec qword [bricks_left]
                    mov rdx, [row_points + rax*8]
                    add [score], rdx
                    add [expected], rdx
                    .if qword [hits] == 0       ; the first one decides the bounce
                        mov [hit_col], r9
                        mov [hit_row], rax
                    .endif
                    inc qword [hits]
                    inc qword [brick_hits]
                    mov [brick_row], rax
                .endif
            .endif
        .endif
        inc rbx
    .endw
    .if qword [hits] == 0
        return 0
    .endif
    invoke bounce_off, qword [hit_col], qword [hit_row]
    return 1
endproc

; bounce_off(col, row) - reflect off brick (col, row): on the axis where the
; ball reaches into the brick the least (it came from that side)
proc bounce_off, col, row
    ; overlaps: x overlap = how far the ball reaches into the brick sideways
    mov rax, [col]
    imul rax, rax, BRICK_W + GAP
    add rax, BRICKS_X                   ; brick left
    cvtsi2sd xmm2, rax                  ; left
    add rax, BRICK_W
    cvtsi2sd xmm3, rax                  ; right
    mov rax, [row]
    imul rax, rax, BRICK_H + GAP
    add rax, BRICKS_Y
    cvtsi2sd xmm4, rax                  ; top
    add rax, BRICK_H
    cvtsi2sd xmm5, rax                  ; bottom
    movsd xmm0, [ball_x]
    movsd xmm1, [ball_y]
    ; ox = min(ball right - left, right - ball left)
    movsd xmm6, xmm0
    addsd xmm6, [f_r]
    subsd xmm6, xmm2
    movsd xmm7, xmm3
    subsd xmm7, xmm0
    addsd xmm7, [f_r]
    minsd xmm6, xmm7                    ; ox
    movsd xmm7, xmm1
    addsd xmm7, [f_r]
    subsd xmm7, xmm4
    movsd xmm8, xmm5
    subsd xmm8, xmm1
    addsd xmm8, [f_r]
    minsd xmm7, xmm8                    ; oy
    .if xmm6 f< xmm7
        ; hit from the side: bounce horizontally, away from the brick
        movsd xmm8, [ball_vx]
        xorpd xmm9, xmm9
        .if xmm0 f< xmm2                ; ball left of the brick: move left
            .if xmm8 f> xmm9
                mulsd xmm8, [f_mone]
            .endif
        .else
            .if xmm8 f< xmm9
                mulsd xmm8, [f_mone]
            .endif
        .endif
        movsd [ball_vx], xmm8
    .else
        movsd xmm8, [ball_vy]
        xorpd xmm9, xmm9
        .if xmm1 f< xmm4                ; ball above the brick: move up
            .if xmm8 f> xmm9
                mulsd xmm8, [f_mone]
            .endif
        .else
            .if xmm8 f< xmm9
                mulsd xmm8, [f_mone]
            .endif
        .endif
        movsd [ball_vy], xmm8
    .endif
endproc

; game_step() - one physics step, done as two half steps: the ball then
; moves at most 4.5 pixels between collision checks, less than its own
; half-size, so it can never get its centre into a brick
proc game_step
    .if qword [state] != ST_PLAY
        return 0
    .endif
    invoke half_step
    .if qword [state] == ST_PLAY
        invoke half_step
    .endif
endproc

proc half_step
    ; move by half the velocity
    movsd xmm2, [ball_vx]
    mulsd xmm2, [f_half]
    movsd xmm0, [ball_x]
    addsd xmm0, xmm2
    movsd xmm2, [ball_vy]
    mulsd xmm2, [f_half]
    movsd xmm1, [ball_y]
    addsd xmm1, xmm2
    ; side walls and ceiling: reflect, and stay inside
    .if xmm0 f< qword [f_r]
        movsd xmm0, [f_r]
        movsd xmm2, [ball_vx]
        andpd xmm2, [abs_mask]          ; move right
        movsd [ball_vx], xmm2
    .elseif xmm0 f> qword [f_w_r]
        movsd xmm0, [f_w_r]
        movsd xmm2, [ball_vx]
        orpd xmm2, [sign_mask]          ; move left
        movsd [ball_vx], xmm2
        inc qword [wall_hits]
    .endif
    .if xmm1 f< qword [f_r]
        movsd xmm1, [f_r]
        movsd xmm2, [ball_vy]
        andpd xmm2, [abs_mask]          ; move down
        movsd [ball_vy], xmm2
        inc qword [wall_hits]
    .endif
    movsd [ball_x], xmm0
    movsd [ball_y], xmm1
    ; paddle: falling ball whose bottom reaches the paddle's top
    movsd xmm2, [ball_vy]
    xorpd xmm3, xmm3
    .if xmm2 f> xmm3 && xmm1 f>= qword [f_pad_top]
        movsd xmm4, xmm0
        subsd xmm4, [paddle_x]          ; offset from the centre
        movsd xmm5, [f_pad_half]
        addsd xmm5, [f_r]
        movsd xmm6, xmm5
        mulsd xmm6, [f_mone]
        .if xmm4 f>= xmm6 && xmm4 f<= xmm5
            movsd xmm1, [f_pad_top]     ; sit on top, then bounce:
            movsd [ball_y], xmm1
            divsd xmm4, xmm5            ; rel = offset / reach: -1 .. 1
            movsd [rel_tmp], xmm4
            rand_double                 ; a tiny random variation, so no
            subsd xmm0, [f_half]        ; bounce pattern repeats forever
            mulsd xmm0, [f_jitter]
            addsd xmm0, [rel_tmp]
            movq rax, xmm0
            invoke set_velocity, rax    ; the edge sends it sideways
            inc qword [paddle_hits]
        .endif
    .endif
    ; bricks
    invoke hit_bricks
    .if qword [bricks_left] == 0
        inc qword [level]               ; next wall, a little faster
        movsd xmm0, [speed]
        addsd xmm0, [f_speedup]
        .if xmm0 f> qword [f_speedmax]
            movsd xmm0, [f_speedmax]
        .endif
        movsd [speed], xmm0
        invoke build_level
        invoke serve
        return 0
    .endif
    ; fell past the paddle
    movsd xmm1, [ball_y]
    .if xmm1 f> qword [f_h]
        dec qword [lives]
        .if qword [lives] == 0
            mov qword [state], ST_OVER
        .else
            invoke serve
        .endif
    .endif
endproc

; game_check() -> rax = 0 if all is consistent, else:
;   1 ball outside the playfield, 2 ball inside a brick,
;   3 score differs from the bricks destroyed, 4 bricks_left is wrong
proc game_check
    uses rbx, r12
    movsd xmm0, [ball_x]
    movsd xmm1, [ball_y]
    .if xmm0 f< qword [f_r] || xmm0 f> qword [f_w_r] || xmm1 f< qword [f_r]
        return 1
    .endif
    mov rax, [score]
    .if rax != [expected]
        return 3
    .endif
    xor ebx, ebx
    xor r12d, r12d
    .while rbx < ROWS * COLS
        movzx eax, byte [bricks + rbx]
        add r12, rax
        inc rbx
    .endw
    .if r12 != [bricks_left]
        return 4
    .endif
    ; the ball's centre must not be inside a brick that still stands
    cvttsd2si rax, xmm0
    cvttsd2si rdx, xmm1
    sub rax, BRICKS_X
    sub rdx, BRICKS_Y
    .if rax >= 0 && rdx >= 0
        mov r8, rdx
        xor edx, edx
        mov ecx, BRICK_W + GAP
        div rcx
        mov r9, rax
        mov r10, rdx
        mov rax, r8
        xor edx, edx
        mov ecx, BRICK_H + GAP
        div rcx
        .if r9 < COLS && rax < ROWS && r10 < BRICK_W && rdx < BRICK_H
            imul rcx, rax, COLS
            add rcx, r9
            .if byte [bricks + rcx] != 0
                return 2
            .endif
        .endif
    .endif
    return 0
endproc

section .rodata
align 16
abs_mask:  dq 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
sign_mask: dq 0x8000000000000000, 0x8000000000000000
