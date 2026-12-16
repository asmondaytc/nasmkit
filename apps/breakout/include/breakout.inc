; breakout.inc - shared definitions of the breakout game

%ifndef BREAKOUT_INC
%define BREAKOUT_INC

%define WIN_W       800
%define WIN_H       600
%define COLS        12
%define ROWS        6
%define BRICK_W     60
%define BRICK_H     20
%define GAP         4
%define BRICKS_X    18              ; left edge of the brick wall
%define BRICKS_Y    70              ; top edge
%define PADDLE_W    100
%define PADDLE_H    14
%define PADDLE_Y    556             ; top of the paddle
%define BALL_R      6               ; half the ball's size
%define STEPS_PER_S 120             ; physics steps per second

%define ST_SERVE    0               ; ball resting on the paddle
%define ST_PLAY     1
%define ST_PAUSE    2
%define ST_OVER     3

; ---- game.asm: rules and physics (no SDL) -------------------------------------
extern ball_x, ball_y, ball_vx, ball_vy     ; doubles (pixels, pixels/step)
extern paddle_x                             ; double: centre of the paddle
extern bricks                               ; ROWS*COLS bytes: 0 = gone
extern bricks_left, score, lives, level, state
extern game_new             ; game_new()
extern game_launch          ; game_launch() - serve the ball
extern game_step            ; game_step() - one physics step
extern game_paddle_to       ; game_paddle_to(x double bits) - move the paddle
extern game_paddle_by       ; game_paddle_by(dx double bits)
extern game_autopilot       ; game_autopilot() - steer the paddle to the ball
extern game_check           ; game_check() -> rax = 0 ok, else a problem code
extern row_points           ; points per row (qwords)
extern paddle_hits, wall_hits, brick_hits, brick_row    ; event counters

; ---- draw.asm ---------------------------------------------------------------
extern draw_frame           ; draw_frame(renderer)

%endif
