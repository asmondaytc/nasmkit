; game_test.asm - text_draw/text_width and generated sounds (see run.sh: audio
; is checked through SDL's disk audio driver)
%include "game.inc"
%include "fmt.inc"
%include "proc.inc"
section .bss
buf: resb 64
section .text
global main
proc main
    uses rbx, r12
    invoke SDL_Init, 0
    invoke SDL_CreateRGBSurfaceWithFormat, 0, 640, 300, 32, SDL_PIXELFORMAT_RGB888
    mov rbx, rax
    invoke SDL_CreateSoftwareRenderer, rbx
    mov r12, rax
    invoke SDL_SetRenderDrawColor, r12, 10, 11, 9, 255
    invoke SDL_RenderClear, r12
    invoke SDL_SetRenderDrawColor, r12, 143, 212, 0, 255
    text_center r12, 320, 20, 6, "GAME OVER"
    print "width of GAME OVER at scale 6: %d\n", rax
    invoke SDL_SetRenderDrawColor, r12, 242, 245, 238, 255
    sprint buf, 64, "score %d   best %d", 1234, 56789
    text_draw r12, 20, 110, 3, buf
    invoke SDL_SetRenderDrawColor, r12, 115, 128, 106, 255
    text_draw r12, 20, 170, 2, `The quick brown fox jumps\nover the lazy dog. 0123456789 !?@#$%&*()[]{}<>+-=/\\|_~^:;,.'"`
    text_width `ab\nabcd`, 1
    print "width of 'ab\\nabcd' at scale 1: %d\n", rax
    invoke SDL_RenderPresent, r12
    invoke SDL_RWFromFile, "game_test_text.bmp", "wb"
    invoke SDL_SaveBMP_RW, rbx, rax, 1
    ; sounds
    sound_init
    print "sound_init -> %d\n", rax
    sound_tone 440, 100, 50
    sound_slide_then 880, 220, 200, 50
    sound_noise_then 150, 80
    sound_busy
    print "queued ms: %d\n", rax
    invoke SDL_Delay, 600
    ; a WAV file (made by run.sh: 0.5 s, stereo, 22050 Hz) converted to
    ; the device format: 0.5 s at 44100 Hz mono = 22050 samples
    sound_load "tone.wav"
    .if rax == 0
        print "sound_load failed\n"
    .else
        mov rbx, rax
        print "wav samples: %d\n", qword [rbx + 8]
        sound_play rbx
        sound_free rbx
    .endif
    sound_load "no-such-file.wav"
    print "missing wav -> %d\n", rax
    return 0
endproc
