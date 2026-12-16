; snake.inc - shared definitions of the snake game

%ifndef SNAKE_INC
%define SNAKE_INC

%define GRID_W      32
%define GRID_H      24
%define CELL        24                      ; pixels per cell
%define WIN_W       (GRID_W * CELL)
%define WIN_H       (GRID_H * CELL)
%define MAX_LEN     (GRID_W * GRID_H)

%define DIR_UP      0
%define DIR_RIGHT   1
%define DIR_DOWN    2
%define DIR_LEFT    3

%define ST_PLAY     0
%define ST_PAUSE    1
%define ST_OVER     2

; ---- game.asm: the rules (no SDL in here) ---------------------------------
extern seg_x, seg_y             ; byte rings: segment cells
extern head, len, dir           ; ring index of the head, length, direction
extern food_x, food_y, score, state
extern interval                 ; double: milliseconds per step
extern game_reset               ; game_reset()
extern game_turn                ; game_turn(new_dir) - queued, no U-turns
extern game_step                ; game_step() -> rax = 1 if food was eaten
extern game_segment             ; game_segment(i) -> rax = x, rdx = y (0 = head)
extern game_autopilot           ; game_autopilot() -> rax = a safe direction

; ---- draw.asm: the picture ------------------------------------------------
extern draw_frame               ; draw_frame(renderer)

%endif
