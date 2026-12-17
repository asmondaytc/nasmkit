; =============================================================================
;  lib/game.asm - text and sound for SDL2 games (game.inc)           (nasmkit)
; =============================================================================
;  Text: a built-in 5x7 pixel font (lib/font5x7.asm), drawn with
;  SDL_RenderFillRect in the renderer's current draw colour.
;  Sound: one SDL audio device, 44100 Hz, 16-bit mono, fed with
;  SDL_QueueAudio. Every sound call is a no-op until sound_init succeeds,
;  so a game without an audio device simply stays silent.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "proc.inc"
%include "sdl2.inc"
%include "heap.inc"

extern nk_font5x7, nk_mem_alloc, nk_mem_free
extern SDL_InitSubSystem, SDL_OpenAudioDevice, SDL_PauseAudioDevice
extern SDL_QueueAudio, SDL_ClearQueuedAudio, SDL_GetQueuedAudioSize
extern SDL_LoadWAV_RW, SDL_FreeWAV, SDL_NewAudioStream, SDL_AudioStreamPut
extern SDL_AudioStreamFlush, SDL_AudioStreamAvailable, SDL_AudioStreamGet
extern SDL_FreeAudioStream

%define RATE          44100
%define AUDIO_S16LSB  0x8010
%define FADE_IN       44                ; 1 ms
%define FADE_OUT      220               ; 5 ms
%define CHAR_W        6                 ; 5 pixels + 1 space
%define LINE_H        9                 ; 7 pixels + 2 space

section .bss
rect:       resb SDL_Rect_size
audio_dev:  resq 1                      ; 0 = no sound
spec_want:  resb 32                     ; SDL_AudioSpec
spec_have:  resb 32
noise_seed: resq 1

section .text
global nk_text_draw, nk_text_width, nk_sound_init, nk_sound_tone
global nk_sound_slide, nk_sound_noise, nk_sound_load, nk_sound_play
global nk_sound_free, nk_sound_busy

; =============================================================================
;  Text
; =============================================================================

; line_width(str) -> rax = characters up to the next \n or NUL
line_len:
    xor eax, eax
.next:
    mov cl, [rdi + rax]
    test cl, cl
    jz .done
    cmp cl, 10
    je .done
    inc rax
    jmp .next
.done:
    ret

; nk_text_width(str, scale) -> rax = width in pixels of the longest line
proc nk_text_width, str, scale
    uses rbx, r12
    mov rbx, [str]
    xor r12d, r12d                      ; longest line, in characters
    .while 1
        mov rdi, rbx
        call line_len
        .if rax > r12
            mov r12, rax
        .endif
        add rbx, rax
        .break byte [rbx] == 0
        inc rbx                         ; skip the \n
    .endw
    .if r12 == 0
        return 0
    .endif
    imul rax, r12, CHAR_W
    dec rax                             ; no space after the last character
    imul rax, [scale]
endproc

; glyph(renderer, x, y, scale, char) - one character; each row is drawn as
; runs of lit pixels (one rectangle per run)
proc glyph, renderer, x, y, scale, char
    uses rbx, r12, r13, r14, r15
    mov rax, [char]
    .if rax u< 32 || rax u> 126
        mov rax, '?'
    .endif
    sub rax, 32
    imul rax, rax, 7
    lea rbx, [nk_font5x7]
    add rbx, rax                        ; this glyph's 7 rows
    xor r12d, r12d                      ; row
    .while r12 < 7
        movzx r13d, byte [rbx + r12]    ; bits of this row
        xor r14d, r14d                  ; column
        .while r14 < 5
            mov ecx, 4
            sub ecx, r14d
            bt r13d, ecx
            .if !carry
                inc r14
                .continue
            .endif
            mov r15, r14                ; a run starts at column r15
            .while r14 < 5
                mov ecx, 4
                sub ecx, r14d
                bt r13d, ecx
                .break !carry
                inc r14
            .endw
            ; rectangle: (x + r15*s, y + row*s, (r14-r15)*s, s)
            mov rax, r15
            imul rax, [scale]
            add rax, [x]
            mov [rect + SDL_Rect.x], eax
            mov rax, r12
            imul rax, [scale]
            add rax, [y]
            mov [rect + SDL_Rect.y], eax
            mov rax, r14
            sub rax, r15
            imul rax, [scale]
            mov [rect + SDL_Rect.w], eax
            mov rax, [scale]
            mov [rect + SDL_Rect.h], eax
            invoke SDL_RenderFillRect, qword [renderer], rect
        .endw
        inc r12
    .endw
endproc

; nk_text_draw(renderer, x, y, scale, str, center) -> rax = width drawn
;   center = 0: x is the left edge; center = 1: each line is centred on x
proc nk_text_draw, renderer, x, y, scale, str, center
    uses rbx, r12, r13, r14
    mov rbx, [str]
    mov r13, [y]
    .while 1
        mov rdi, rbx
        call line_len
        mov r14, rax                    ; characters in this line
        mov r12, [x]
        .if qword [center] != 0 && r14 > 0
            imul rax, r14, CHAR_W
            dec rax
            imul rax, [scale]
            shr rax, 1
            sub r12, rax                ; start half the width to the left
        .endif
        .while r14 > 0
            movzx eax, byte [rbx]
            invoke glyph, qword [renderer], r12, r13, qword [scale], rax
            mov rax, [scale]
            imul rax, rax, CHAR_W
            add r12, rax
            inc rbx
            dec r14
        .endw
        .break byte [rbx] == 0
        inc rbx                         ; past the \n
        mov rax, [scale]
        imul rax, rax, LINE_H
        add r13, rax
    .endw
    invoke nk_text_width, qword [str], qword [scale]
endproc

; =============================================================================
;  Sound
; =============================================================================

; nk_sound_init() -> rax = 0, or -1 if there is no audio
proc nk_sound_init
    .if qword [audio_dev] != 0
        return 0
    .endif
    invoke SDL_InitSubSystem, SDL_INIT_AUDIO
    .if eax != 0
        return -1
    .endif
    mov dword [spec_want], RATE                 ; freq
    mov word [spec_want + 4], AUDIO_S16LSB      ; format
    mov byte [spec_want + 6], 1                 ; channels
    mov word [spec_want + 8], 1024              ; samples per callback block
    mov qword [spec_want + 16], 0               ; no callback: we queue
    invoke SDL_OpenAudioDevice, 0, 0, spec_want, spec_have, 0
    .if eax == 0
        return -1
    .endif
    mov eax, eax
    mov [audio_dev], rax
    invoke SDL_PauseAudioDevice, qword [audio_dev], 0   ; start playing
    return 0
endproc

; queue(samples, count, append) - hand samples to the device, after the
; sound that is playing (append = 1) or instead of it (append = 0)
proc queue, samples, count, append
    .if qword [append] == 0
        invoke SDL_ClearQueuedAudio, qword [audio_dev]
    .endif
    mov rax, [count]
    add rax, rax                        ; bytes
    invoke SDL_QueueAudio, qword [audio_dev], qword [samples], rax
endproc

; envelope(i, n, amplitude) -> rax = amplitude faded in/out at the ends
proc envelope, i, n, amp
    mov rax, [amp]
    mov rcx, [i]
    .if rcx < FADE_IN
        imul rax, rcx
        mov ecx, FADE_IN
        cqo
        idiv rcx
        return rax
    .endif
    mov rcx, [n]
    sub rcx, [i]                        ; samples left
    .if rcx < FADE_OUT
        imul rax, rcx
        mov ecx, FADE_OUT
        cqo
        idiv rcx
    .endif
endproc

; samples_for(ms) -> rax = number of samples
proc samples_for, ms
    mov rax, [ms]
    imul rax, rax, RATE
    xor edx, edx
    mov ecx, 1000
    div rcx
endproc

; nk_sound_slide(freq1, freq2, ms, volume, append) - a square wave whose
; pitch moves from freq1 to freq2 (equal: a plain tone); volume 0..100
proc nk_sound_slide, f1, f2, ms, volume, append
    uses rbx, r12, r13, r14, r15
    local buf, n, step, amp
    .if qword [audio_dev] == 0
        return 0
    .endif
    invoke samples_for, qword [ms]
    .if rax == 0
        return 0
    .endif
    mov [n], rax
    add rax, rax
    mem_alloc rax
    .if rax == 0
        return 0
    .endif
    mov [buf], rax
    mov rax, [volume]
    .if rax u> 100
        mov rax, 100
    .endif
    imul rax, rax, 300                  ; 100 -> 30000 of 32767
    mov [amp], rax
    ; phase increment per sample = f * 2^32 / RATE (32.32 fixed point in r13)
    mov rax, [f1]
    shl rax, 32
    xor edx, edx
    mov ecx, RATE
    div rcx
    mov r13, rax                        ; increment now
    mov rax, [f2]
    shl rax, 32
    xor edx, edx
    div rcx
    sub rax, r13                        ; total change of the increment
    cqo
    idiv qword [n]
    mov [step], rax                     ; change per sample
    xor r12d, r12d                      ; phase (low 32 bits matter)
    xor ebx, ebx                        ; sample index
    .while rbx < [n]
        invoke envelope, rbx, qword [n], qword [amp]
        bt r12d, 31                     ; second half of the period: negative
        .if carry
            neg rax
        .endif
        mov rcx, [buf]
        mov [rcx + rbx*2], ax
        add r12, r13
        add r13, [step]
        inc rbx
    .endw
    invoke queue, qword [buf], qword [n], qword [append]
    mem_free qword [buf]
endproc

; nk_sound_tone(freq, ms, volume, append)
proc nk_sound_tone, freq, ms, volume, append
    invoke nk_sound_slide, qword [freq], qword [freq], qword [ms], qword [volume], qword [append]
endproc

; nk_sound_noise(ms, volume, append) - white noise that fades out: a crash
proc nk_sound_noise, ms, volume, append
    uses rbx, r12
    local buf, n, amp
    .if qword [audio_dev] == 0
        return 0
    .endif
    invoke samples_for, qword [ms]
    .if rax == 0
        return 0
    .endif
    mov [n], rax
    add rax, rax
    mem_alloc rax
    .if rax == 0
        return 0
    .endif
    mov [buf], rax
    mov rax, [volume]
    .if rax u> 100
        mov rax, 100
    .endif
    imul rax, rax, 300
    mov [amp], rax
    .if qword [noise_seed] == 0
        mov rax, 0x2545F4914F6CDD1D     ; (a 64-bit constant needs a register)
        mov [noise_seed], rax
    .endif
    xor ebx, ebx
    .while rbx < [n]
        mov rax, [noise_seed]           ; xorshift64
        mov rdx, rax
        shl rdx, 13
        xor rax, rdx
        mov rdx, rax
        shr rdx, 7
        xor rax, rdx
        mov rdx, rax
        shl rdx, 17
        xor rax, rdx
        mov [noise_seed], rax
        movsx r12, ax                   ; -32768 .. 32767
        mov rax, [n]                    ; linear fade: amp * (n - i) / n
        sub rax, rbx
        imul rax, [amp]
        cqo
        idiv qword [n]
        imul rax, r12
        sar rax, 15
        mov rcx, [buf]
        mov [rcx + rbx*2], ax
        inc rbx
    .endw
    invoke queue, qword [buf], qword [n], qword [append]
    mem_free qword [buf]
endproc

; nk_sound_load(path) -> rax = sound (free with nk_sound_free), or 0.
;   Any WAV that SDL reads is converted to the device format once here.
;   Works before sound_init too.
proc nk_sound_load, path
    uses rbx, r12, r13, r14
    local spec:32, wav, wavlen, stream
    invoke SDL_RWFromFile, qword [path], "rb"
    .if rax == 0
        return 0
    .endif
    lea rcx, [spec]
    lea rdx, [wav]
    lea r8, [wavlen]
    invoke SDL_LoadWAV_RW, rax, 1, rcx, rdx, r8
    .if rax == 0
        return 0
    .endif
    movzx eax, word [spec + 4]          ; format
    movzx ecx, byte [spec + 6]          ; channels
    mov edx, [spec]                     ; frequency
    invoke SDL_NewAudioStream, rax, rcx, rdx, AUDIO_S16LSB, 1, RATE
    mov [stream], rax
    .if rax == 0
        invoke SDL_FreeWAV, qword [wav]
        return 0
    .endif
    mov eax, [wavlen]
    invoke SDL_AudioStreamPut, qword [stream], qword [wav], rax
    invoke SDL_AudioStreamFlush, qword [stream]
    invoke SDL_AudioStreamAvailable, qword [stream]
    mov r12d, eax                       ; converted bytes
    mem_alloc 16                        ; struct { samples, count }
    mov rbx, rax
    xor r13d, r13d
    .if rbx != 0
        mem_alloc r12
        mov r13, rax
    .endif
    .if r13 == 0                        ; out of memory: free what there is
        .if rbx != 0
            mem_free rbx
        .endif
        invoke SDL_FreeAudioStream, qword [stream]
        invoke SDL_FreeWAV, qword [wav]
        return 0
    .endif
    invoke SDL_AudioStreamGet, qword [stream], r13, r12
    invoke SDL_FreeAudioStream, qword [stream]
    invoke SDL_FreeWAV, qword [wav]
    mov [rbx], r13
    shr r12, 1
    mov [rbx + 8], r12                  ; samples
    return rbx
endproc

; nk_sound_play(sound, append)
proc nk_sound_play, sound, append
    mov rax, [sound]
    .if qword [audio_dev] == 0 || rax == 0
        return 0
    .endif
    invoke queue, qword [rax], qword [rax + 8], qword [append]
endproc

proc nk_sound_free, sound
    mov rax, [sound]
    .if rax != 0
        mem_free qword [rax]
        mem_free qword [sound]
    .endif
endproc

; nk_sound_busy() -> rax = milliseconds of sound still waiting to be played
proc nk_sound_busy
    .if qword [audio_dev] == 0
        return 0
    .endif
    invoke SDL_GetQueuedAudioSize, qword [audio_dev]
    mov eax, eax
    shr rax, 1                          ; samples
    imul rax, rax, 1000
    xor edx, edx
    mov ecx, RATE
    div rcx
endproc
