; =============================================================================
;  sdl2.inc - SDL2 from NASM                                        (nasmkit)
; =============================================================================
;  Program must define "global main". nkbuild links `pkg-config --libs sdl2`
;  when it sees this include. All calls go through ccall.
;
;    ccall SDL_Init, SDL_INIT_VIDEO
;    ccall SDL_CreateWindow, title, SDL_WINDOWPOS_CENTERED, \
;          SDL_WINDOWPOS_CENTERED, 640, 480, SDL_WINDOW_SHOWN
; =============================================================================

%ifndef NASMKIT_SDL2_INC
%define NASMKIT_SDL2_INC

%include "ccall.inc"

extern SDL_Init, SDL_Quit, SDL_GetError, SDL_Delay, SDL_GetTicks
extern SDL_CreateWindow, SDL_DestroyWindow, SDL_SetWindowTitle
extern SDL_CreateRenderer, SDL_DestroyRenderer, SDL_RenderPresent
extern SDL_SetRenderDrawColor, SDL_RenderClear, SDL_RenderFillRect
extern SDL_RenderDrawRect, SDL_RenderDrawLine, SDL_RenderDrawPoint
extern SDL_CreateTexture, SDL_DestroyTexture, SDL_UpdateTexture, SDL_RenderCopy
extern SDL_PollEvent, SDL_WaitEvent, SDL_GetKeyboardState, SDL_GetMouseState
extern SDL_ShowSimpleMessageBox, SDL_SetRenderDrawBlendMode, SDL_RenderFillRects
extern SDL_CreateRGBSurfaceWithFormat, SDL_CreateSoftwareRenderer, SDL_FreeSurface
extern SDL_RWFromFile, SDL_SaveBMP_RW
extern SDL_SetWindowMinimumSize, SDL_RenderSetLogicalSize

; SDL_Init flags
%define SDL_INIT_TIMER          0x0001
%define SDL_INIT_AUDIO          0x0010
%define SDL_INIT_VIDEO          0x0020
%define SDL_INIT_EVENTS         0x4000

; windows / renderer
%define SDL_WINDOWPOS_CENTERED  0x2FFF0000
%define SDL_WINDOWPOS_UNDEFINED 0x1FFF0000
%define SDL_WINDOW_FULLSCREEN   0x0001
%define SDL_WINDOW_SHOWN        0x0004
%define SDL_WINDOW_RESIZABLE    0x0020
%define SDL_RENDERER_SOFTWARE      1
%define SDL_RENDERER_ACCELERATED   2
%define SDL_RENDERER_PRESENTVSYNC  4

%define SDL_PIXELFORMAT_RGB888      0x16161804
%define SDL_BLENDMODE_NONE      0
%define SDL_BLENDMODE_BLEND     1

; events: SDL_Event is a 56-byte union; .type is the dword at offset 0
%define SDL_EVENT_SIZE          56
%define SDL_QUIT                0x100
%define SDL_KEYDOWN             0x300
%define SDL_KEYUP               0x301
%define SDL_MOUSEMOTION         0x400
%define SDL_MOUSEBUTTONDOWN     0x401
%define SDL_MOUSEBUTTONUP       0x402
%define ev_type                 0       ; dword
%define ev_key_scancode         16      ; dword (SDL_KEYDOWN/UP)
%define ev_key_sym              20      ; dword  SDLK_* value
%define ev_key_repeat           13      ; byte: 1 if the key is auto-repeating
%define ev_motion_x             20      ; dword (SDL_MOUSEMOTION)
%define ev_motion_y             24
%define ev_button_x             20      ; dword (SDL_MOUSEBUTTON*)
%define ev_button_y             24

; key symbols (SDLK_*)
%define SDLK_RETURN     13
%define SDLK_ESCAPE     27
%define SDLK_SPACE      32
%define SDLK_RIGHT      0x4000004F
%define SDLK_LEFT       0x40000050
%define SDLK_DOWN       0x40000051
%define SDLK_UP         0x40000052

; SDL_Rect { int x, y, w, h }
struc SDL_Rect
  .x: resd 1
  .y: resd 1
  .w: resd 1
  .h: resd 1
endstruc

%endif ; NASMKIT_SDL2_INC
