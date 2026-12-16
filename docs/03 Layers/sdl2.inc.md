---
tags: [layer]
file: include/sdl2.inc
---
# sdl2.inc

Games and animation with SDL2: a window, a 2D renderer (rectangles, lines, points, textures), keyboard and mouse events, and timing. The file declares the SDL functions, defines the flags, event types, key codes and event field offsets, and the `SDL_Rect` structure. There are no macros: every function is called with [[ccall]].

```nasm
%include "sdl2.inc"
global main
```

## When to use it
- Real-time programs with a frame loop: games, simulations, visualisations.
- Drawing individual pixels fast (a streaming texture updated each frame).
- For forms, buttons and text widgets use [[gtk.inc]]; for text-mode screens use [[ncurses.inc]] or [[term_ansi.inc]].
- **Text and sound:** SDL draws no text and has no simple sound effects; include [[game.inc]] instead of (or as well as) `sdl2.inc` for a pixel font ([[text_draw]], [[text_center]]) and generated or WAV sounds ([[sound_tone]], [[sound_play]]). It includes `sdl2.inc` itself.

## What it includes
- [[ccall.inc]] (and through it [[syscalls.inc]]).

## Linking
- The program must define **`global main`**, written with [[cfunc]].
- `nkbuild` sees `%include "sdl2.inc"` and adds `pkg-config --libs sdl2` (`-lSDL2`). See [[Building with nkbuild#Linking rules]].

## How an SDL program runs
1. `ccall SDL_Init, SDL_INIT_VIDEO` (`eax` = 0 on success).
2. `SDL_CreateWindow`, then `SDL_CreateRenderer` on the window. Both return a pointer, or NULL on failure: `SDL_GetError` then returns the reason as a C string.
3. Frame loop: drain the event queue with `SDL_PollEvent` until it returns 0, update your state, draw, `SDL_RenderPresent`, wait (`SDL_Delay`, or vsync).
4. Destroy the renderer and window, `SDL_Quit`, return from `main`.

## Declared functions
| Function | C prototype | What it does |
|---|---|---|
| `SDL_Init` | `int SDL_Init(Uint32 flags)` | start subsystems: `SDL_INIT_VIDEO` etc.; `eax` = 0 or negative |
| `SDL_Quit` | `void SDL_Quit(void)` | shut everything down |
| `SDL_GetError` | `const char *SDL_GetError(void)` | message for the last failure |
| `SDL_Delay` | `void SDL_Delay(Uint32 ms)` | sleep |
| `SDL_GetTicks` | `Uint32 SDL_GetTicks(void)` | milliseconds since `SDL_Init` (`eax`) |
| `SDL_CreateWindow` | `SDL_Window *SDL_CreateWindow(const char *title, int x, int y, int w, int h, Uint32 flags)` | 6 arguments: `ccall SDL_CreateWindow, title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 640, 480, SDL_WINDOW_SHOWN` |
| `SDL_DestroyWindow` | `void SDL_DestroyWindow(SDL_Window *w)` | close it |
| `SDL_SetWindowTitle` | `void SDL_SetWindowTitle(SDL_Window *w, const char *title)` | change the title (e.g. show a score) |
| `SDL_CreateRenderer` | `SDL_Renderer *SDL_CreateRenderer(SDL_Window *w, int index, Uint32 flags)` | `index` -1 = first suitable driver |
| `SDL_DestroyRenderer` | `void SDL_DestroyRenderer(SDL_Renderer *r)` | free it |
| `SDL_SetRenderDrawColor` | `int SDL_SetRenderDrawColor(SDL_Renderer *r, Uint8 red, Uint8 green, Uint8 blue, Uint8 alpha)` | color for the next clear/draw (0–255 each) |
| `SDL_RenderClear` | `int SDL_RenderClear(SDL_Renderer *r)` | fill the whole target with the draw color |
| `SDL_RenderFillRect` | `int SDL_RenderFillRect(SDL_Renderer *r, const SDL_Rect *rect)` | filled rectangle (`rect` NULL = everything) |
| `SDL_RenderDrawRect` | `int SDL_RenderDrawRect(SDL_Renderer *r, const SDL_Rect *rect)` | rectangle outline |
| `SDL_RenderDrawLine` | `int SDL_RenderDrawLine(SDL_Renderer *r, int x1, int y1, int x2, int y2)` | line |
| `SDL_RenderDrawPoint` | `int SDL_RenderDrawPoint(SDL_Renderer *r, int x, int y)` | single pixel |
| `SDL_RenderPresent` | `void SDL_RenderPresent(SDL_Renderer *r)` | show the frame |
| `SDL_CreateTexture` | `SDL_Texture *SDL_CreateTexture(SDL_Renderer *r, Uint32 format, int access, int w, int h)` | pixel buffer on the GPU; for ARGB8888 streaming: format `0x16362004`, access 1 |
| `SDL_UpdateTexture` | `int SDL_UpdateTexture(SDL_Texture *t, const SDL_Rect *rect, const void *pixels, int pitch)` | upload pixels (`pitch` = bytes per row) |
| `SDL_RenderCopy` | `int SDL_RenderCopy(SDL_Renderer *r, SDL_Texture *t, const SDL_Rect *src, const SDL_Rect *dst)` | draw a texture (NULL, NULL = whole texture, whole window) |
| `SDL_DestroyTexture` | `void SDL_DestroyTexture(SDL_Texture *t)` | free it |
| `SDL_PollEvent` | `int SDL_PollEvent(SDL_Event *ev)` | next event into a 56-byte buffer; `eax` = 1, or 0 when the queue is empty |
| `SDL_WaitEvent` | `int SDL_WaitEvent(SDL_Event *ev)` | wait for the next event (for programs that only react to input) |
| `SDL_GetKeyboardState` | `const Uint8 *SDL_GetKeyboardState(int *numkeys)` | `rax` = array of key states indexed by scancode (1 = held); `numkeys` may be NULL |
| `SDL_GetMouseState` | `Uint32 SDL_GetMouseState(int *x, int *y)` | mouse position into two dwords; `eax` = button bits |
| `SDL_ShowSimpleMessageBox` | `int SDL_ShowSimpleMessageBox(Uint32 flags, const char *title, const char *msg, SDL_Window *parent)` | message box; flags `0x10` error, `0x20` warning, `0x40` info |
| `SDL_SetRenderDrawBlendMode` | `int SDL_SetRenderDrawBlendMode(SDL_Renderer *r, SDL_BlendMode mode)` | `SDL_BLENDMODE_BLEND`: the alpha of the draw colour makes shapes see-through |
| `SDL_RenderFillRects` | `int SDL_RenderFillRects(SDL_Renderer *r, const SDL_Rect *rects, int count)` | many filled rectangles in one call (an array of `SDL_Rect`) |
| `SDL_RenderSetLogicalSize` | `int SDL_RenderSetLogicalSize(SDL_Renderer *r, int w, int h)` | draw in fixed coordinates, scaled to the window |
| `SDL_SetWindowMinimumSize` | `void SDL_SetWindowMinimumSize(SDL_Window *w, int min_w, int min_h)` | for resizable windows |
| `SDL_CreateRGBSurfaceWithFormat` | `SDL_Surface *SDL_CreateRGBSurfaceWithFormat(Uint32 flags, int w, int h, int depth, Uint32 format)` | an image in memory: `ccall ..., 0, 640, 480, 32, SDL_PIXELFORMAT_RGB888` |
| `SDL_CreateSoftwareRenderer` | `SDL_Renderer *SDL_CreateSoftwareRenderer(SDL_Surface *s)` | a renderer that draws into that surface: no window, no display needed |
| `SDL_FreeSurface` | `void SDL_FreeSurface(SDL_Surface *s)` | free it |
| `SDL_RWFromFile` | `SDL_RWops *SDL_RWFromFile(const char *file, const char *mode)` | open a file for SDL (`"wb"` to write) |
| `SDL_SaveBMP_RW` | `int SDL_SaveBMP_RW(SDL_Surface *s, SDL_RWops *dst, int freedst)` | save a surface as BMP; `freedst` 1 closes the file. (`SDL_SaveBMP` in C is a macro over this.) `eax` = 0 or negative |

Arguments declared as `Uint8`, `Uint32` or `int` take any 64-bit register or immediate; the callee reads only the bits it needs.

## Events
`SDL_Event` is a 56-byte union. Reserve one with `resb SDL_EVENT_SIZE`, pass its address to `SDL_PollEvent`, then read the dword at offset 0 (`ev_type`) to see which event it is:

```nasm
section .bss
event: resb SDL_EVENT_SIZE
section .text
    ccall SDL_PollEvent, event
    test eax, eax
    jz .no_more_events
    cmp dword [event + ev_type], SDL_KEYDOWN
    jne .not_key
    cmp dword [event + ev_key_sym], SDLK_ESCAPE
    je .quit
```

| Event type | Fields (dword offsets) |
|---|---|
| `SDL_QUIT` | none: the window was closed |
| `SDL_KEYDOWN`, `SDL_KEYUP` | `ev_key_scancode` (16), `ev_key_sym` (20, an `SDLK_*` value) |
| `SDL_MOUSEMOTION` | `ev_motion_x` (20), `ev_motion_y` (24) |
| `SDL_MOUSEBUTTONDOWN`, `SDL_MOUSEBUTTONUP` | `ev_button_x` (20), `ev_button_y` (24); the button number is the **byte** at offset 16 (1 left, 2 middle, 3 right), not named in `sdl2.inc` |

All values: [[SDL2 Constants]].

## SDL_Rect
`sdl2.inc` defines the structure with NASM's `struc`: four dwords, 16 bytes.

| Field | Offset | Type |
|---|---|---|
| `SDL_Rect.x` | 0 | dword |
| `SDL_Rect.y` | 4 | dword |
| `SDL_Rect.w` | 8 | dword |
| `SDL_Rect.h` | 12 | dword |

`SDL_Rect_size` = 16. Define one with `istruc` (see the program below) and change it with 32-bit moves: `mov dword [rect + SDL_Rect.x], 10`, `add [rect + SDL_Rect.y], eax`.

## Constants
Init flags, window and renderer flags, event types, `ev_*` offsets and `SDLK_*` key codes: [[SDL2 Constants]].

## Minimal program
```nasm
; l_sdl.asm - sdl2.inc: open a window, draw a rectangle, quit on Esc or close
%include "sdl2.inc"

extern printf

cstr title,   "Hello SDL2"
cstr err_fmt, "SDL error: %s", 10
cstr bye,     "quit after %d frames", 10

section .data
rect: istruc SDL_Rect
        at SDL_Rect.x, dd 100
        at SDL_Rect.y, dd 80
        at SDL_Rect.w, dd 120
        at SDL_Rect.h, dd 60
      iend

section .bss
event: resb SDL_EVENT_SIZE

section .text
global main
cfunc main
    ccall SDL_Init, SDL_INIT_VIDEO          ; eax = 0 on success
    test eax, eax
    jnz .fail
    ccall SDL_CreateWindow, title, SDL_WINDOWPOS_CENTERED, \
          SDL_WINDOWPOS_CENTERED, 320, 240, SDL_WINDOW_SHOWN
    test rax, rax
    jz .fail
    mov r12, rax                            ; r12 = window
    ccall SDL_CreateRenderer, r12, -1, SDL_RENDERER_SOFTWARE
    test rax, rax
    jz .fail
    mov r13, rax                            ; r13 = renderer
    xor r14d, r14d                          ; r14 = frame counter

.frame:
    ccall SDL_PollEvent, event              ; eax = 1 if an event was read
    test eax, eax
    jz .draw
    cmp dword [event + ev_type], SDL_QUIT
    je .quit
    cmp dword [event + ev_type], SDL_KEYDOWN
    jne .frame
    cmp dword [event + ev_key_sym], SDLK_ESCAPE
    je .quit
    jmp .frame
.draw:
    ccall SDL_SetRenderDrawColor, r13, 20, 20, 40, 255
    ccall SDL_RenderClear, r13
    ccall SDL_SetRenderDrawColor, r13, 250, 200, 0, 255
    ccall SDL_RenderFillRect, r13, rect
    ccall SDL_RenderPresent, r13
    ccall SDL_Delay, 16
    inc r14
    cmp r14, 300                            ; stop by itself after ~5 seconds
    jb .frame
.quit:
    ccall printf, bye, r14
    ccall SDL_DestroyRenderer, r13
    ccall SDL_DestroyWindow, r12
    ccall SDL_Quit
    xor eax, eax
    jmp .ret
.fail:
    ccall SDL_GetError
    ccall printf, err_fmt, rax
    mov eax, 1
.ret:
cret
```
On a desktop it shows a yellow rectangle on dark blue for about five seconds (Esc or closing the window ends it sooner). Run headless with SDL's dummy video driver, as the docs were tested:
```sh
SDL_VIDEODRIVER=dummy ./build/l_sdl
```
```text
quit after 300 frames
```

## Notes
- **Check every pointer** returned by `SDL_Create*`: on failure it is NULL, and passing NULL on crashes later. Print `SDL_GetError` to learn why.
- **Drain all events every frame** (loop until `SDL_PollEvent` returns 0). Otherwise the window stops responding and the desktop may offer to kill it.
- **`SDL_QUIT` is the event type 0x100**; `SDL_Quit` is the function. NASM names are case-sensitive, so both coexist.
- **Frame timing:** with `SDL_RENDERER_PRESENTVSYNC`, `SDL_RenderPresent` waits for the display refresh, and no `SDL_Delay` is needed. Without it, delay about 16 ms per frame for 60 frames per second.
- **Drawing without a window** (screenshots, automated tests): create a surface with `SDL_CreateRGBSurfaceWithFormat`, a renderer for it with `SDL_CreateSoftwareRenderer`, draw with the same calls as on screen, then save it with `SDL_SaveBMP_RW, surface, rax_from_SDL_RWFromFile, 1`. `SDL_Init` with 0 is enough; no display is touched. [[Application - snake]] uses this for its `--shot` mode, and the test suite checks the picture.
- **Held keys repeat:** `SDL_KEYDOWN` arrives again while a key is held. `byte [event + ev_key_repeat]` is 1 for those repeats; ignore them for keys that toggle something (pause).
- `SDL_GetMouseState` and `SDL_GetKeyboardState` read the current state, useful for continuous movement while a key is held; events are better for single presses.

## See also
- [[game.inc]]: text and sound on top of this layer
- [[Application - snake]], [[Application - breakout]]: complete games built on this layer
- [[Recipe - SDL2 Game Loop]]
- [[Example - sdl_demo]]
- [[SDL2 Constants]]
- [[ccall]], [[cfunc]]
