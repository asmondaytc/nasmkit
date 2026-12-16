; =============================================================================
;  game.inc - text and sound for SDL2 games                         (nasmkit)
; =============================================================================
;  Includes sdl2.inc; nkbuild links SDL2 when it sees this include.
;
;  TEXT (a built-in 5x7 pixel font, all printable ASCII; drawn in the
;  renderer's current colour: set it with SDL_SetRenderDrawColor first)
;    text_draw   REN, X, Y, SCALE, STR    left edge at X; rax = width (px)
;    text_center REN, X, Y, SCALE, STR    every line centred on X
;    text_width  STR, SCALE               rax = width of the longest line
;  A character is 5x7 pixels with 1 pixel between characters and 2 between
;  lines, all times SCALE: 6*SCALE wide, 9*SCALE per line. \n starts a line.
;  STR may be a literal ("GAME OVER") or a pointer (sprint into a buffer).
;
;  SOUND (44100 Hz, 16-bit mono square waves and noise, made on the fly)
;    sound_init                     rax = 0, or -1 without an audio device;
;                                   every other sound call is a no-op then
;    sound_tone  FREQ, MS [, VOL]   a beep (VOL 0..100, default 50)
;    sound_slide F1, F2, MS [, VOL] pitch moving from F1 to F2 Hz
;    sound_noise MS [, VOL]         noise fading out (explosions, crashes)
;    sound_load  "file.wav"         rax = sound handle (0 if unreadable)
;    sound_play  SOUND              play a loaded sound
;    sound_free  SOUND
;    sound_busy                     rax = ms still queued to play
;  These stop whatever sound is playing and start the new one at once. The
;  *_then forms (sound_tone_then, sound_slide_then, sound_noise_then,
;  sound_play_then) play after it instead: use them for tunes.
;  Macros clobber rax, rcx, rdx, rsi, rdi, r8-r11 and xmm registers.
; =============================================================================

%ifndef NASMKIT_GAME_INC
%define NASMKIT_GAME_INC

%include "sdl2.inc"

%ifndef NASMKIT_BUILDING_LIB
extern nk_text_draw, nk_text_width, nk_sound_init, nk_sound_tone
extern nk_sound_slide, nk_sound_noise, nk_sound_load, nk_sound_play
extern nk_sound_free, nk_sound_busy
%endif

%macro text_draw 5.nolist
  ccall nk_text_draw, %1, %2, %3, %4, %5, 0
%endmacro
%macro text_center 5.nolist
  ccall nk_text_draw, %1, %2, %3, %4, %5, 1
%endmacro
%macro text_width 2.nolist
  ccall nk_text_width, %1, %2
%endmacro

%macro sound_init 0.nolist
  ccall nk_sound_init
%endmacro
%macro sound_tone 2-3.nolist 50
  ccall nk_sound_tone, %1, %2, %3, 0
%endmacro
%macro sound_tone_then 2-3.nolist 50
  ccall nk_sound_tone, %1, %2, %3, 1
%endmacro
%macro sound_slide 3-4.nolist 50
  ccall nk_sound_slide, %1, %2, %3, %4, 0
%endmacro
%macro sound_slide_then 3-4.nolist 50
  ccall nk_sound_slide, %1, %2, %3, %4, 1
%endmacro
%macro sound_noise 1-2.nolist 50
  ccall nk_sound_noise, %1, %2, 0
%endmacro
%macro sound_noise_then 1-2.nolist 50
  ccall nk_sound_noise, %1, %2, 1
%endmacro
%macro sound_load 1.nolist
  ccall nk_sound_load, %1
%endmacro
%macro sound_play 1.nolist
  ccall nk_sound_play, %1, 0
%endmacro
%macro sound_play_then 1.nolist
  ccall nk_sound_play, %1, 1
%endmacro
%macro sound_free 1.nolist
  ccall nk_sound_free, %1
%endmacro
%macro sound_busy 0.nolist
  ccall nk_sound_busy
%endmacro

%endif ; NASMKIT_GAME_INC
