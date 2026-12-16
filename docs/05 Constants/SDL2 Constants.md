---
tags: [constants]
source: include/sdl2.inc
---
# SDL2 Constants

Initialisation flags, window and renderer flags, event types, event field offsets, key codes and the `SDL_Rect` structure, from [[sdl2.inc]].

## SDL_Init flags
OR together for `SDL_Init`.

| Name | Value | Subsystem |
|---|---|---|
| `SDL_INIT_TIMER` | 0x0001 | timers |
| `SDL_INIT_AUDIO` | 0x0010 | audio |
| `SDL_INIT_VIDEO` | 0x0020 | video (windows, renderer); also starts events |
| `SDL_INIT_EVENTS` | 0x4000 | the event queue alone |

## Windows
| Name | Value | Used with |
|---|---|---|
| `SDL_WINDOWPOS_CENTERED` | 0x2FFF0000 | x or y of `SDL_CreateWindow`: center on screen |
| `SDL_WINDOWPOS_UNDEFINED` | 0x1FFF0000 | x or y: let the window manager choose |
| `SDL_WINDOW_FULLSCREEN` | 0x0001 | flags: full screen |
| `SDL_WINDOW_SHOWN` | 0x0004 | flags: visible at once |
| `SDL_WINDOW_RESIZABLE` | 0x0020 | flags: the user may resize it |

## Renderer
Flags for `SDL_CreateRenderer`; OR them together.

| Name | Value | Meaning |
|---|---|---|
| `SDL_RENDERER_SOFTWARE` | 1 | draw with the CPU (always available, also headless) |
| `SDL_RENDERER_ACCELERATED` | 2 | use the GPU |
| `SDL_RENDERER_PRESENTVSYNC` | 4 | `SDL_RenderPresent` waits for the display refresh: steady frame rate without `SDL_Delay` |

## Surfaces and blending

| Name | Value | Meaning |
|---|---|---|
| `SDL_PIXELFORMAT_RGB888` | 0x16161804 | 32 bits per pixel, 8 bits each of red, green, blue (the top byte unused): the format for `SDL_CreateRGBSurfaceWithFormat` when you render into memory |
| `SDL_BLENDMODE_NONE` | 0 | `SDL_SetRenderDrawBlendMode`: draw colours replace what is there (the default) |
| `SDL_BLENDMODE_BLEND` | 1 | alpha blending: a colour with alpha 120 is drawn see-through (used to dim the screen) |

## Events
`SDL_PollEvent` fills a 56-byte buffer. The dword at offset `ev_type` tells which event it is; the other fields depend on the type.

| Name | Value | Meaning |
|---|---|---|
| `SDL_EVENT_SIZE` | 56 | bytes to reserve for one `SDL_Event`: `resb SDL_EVENT_SIZE` |
| `SDL_QUIT` | 0x100 | the window was closed (not the function `SDL_Quit`) |
| `SDL_KEYDOWN` | 0x300 | a key was pressed (repeats while held) |
| `SDL_KEYUP` | 0x301 | a key was released |
| `SDL_MOUSEMOTION` | 0x400 | the mouse moved |
| `SDL_MOUSEBUTTONDOWN` | 0x401 | a mouse button was pressed |
| `SDL_MOUSEBUTTONUP` | 0x402 | a mouse button was released |

## Event field offsets
All fields are dwords, except `ev_key_repeat`, which is a byte; read them with `dword [event + ev_…]` or a 32-bit register.

| Name | Value | Valid for | Field |
|---|---|---|---|
| `ev_type` | 0 | every event | event type (`SDL_QUIT`, …) |
| `ev_key_scancode` | 16 | `SDL_KEYDOWN`, `SDL_KEYUP` | physical key position (index into `SDL_GetKeyboardState`) |
| `ev_key_sym` | 20 | `SDL_KEYDOWN`, `SDL_KEYUP` | key code: `SDLK_*` or the character |
| `ev_key_repeat` | 13 | `SDL_KEYDOWN` | **byte**: 1 if this is an automatic repeat of a held key, 0 for a real press: `movzx ecx, byte [event + ev_key_repeat]` |
| `ev_motion_x` | 20 | `SDL_MOUSEMOTION` | mouse x in window pixels |
| `ev_motion_y` | 24 | `SDL_MOUSEMOTION` | mouse y |
| `ev_button_x` | 20 | `SDL_MOUSEBUTTON*` | x where the button changed |
| `ev_button_y` | 24 | `SDL_MOUSEBUTTON*` | y |

The mouse button number (1 left, 2 middle, 3 right) is the **byte** at offset 16 of a button event: `movzx eax, byte [event + 16]`.

## Key codes
`ev_key_sym` values. Printable keys use their lower-case ASCII code: `'a'` = 97, `'1'` = 49.

| Name | Value | Key |
|---|---|---|
| `SDLK_RETURN` | 13 | Enter |
| `SDLK_ESCAPE` | 27 | Esc |
| `SDLK_SPACE` | 32 | space bar |
| `SDLK_RIGHT` | 0x4000004F | right arrow |
| `SDLK_LEFT` | 0x40000050 | left arrow |
| `SDLK_DOWN` | 0x40000051 | down arrow |
| `SDLK_UP` | 0x40000052 | up arrow |

```nasm
    cmp dword [event + ev_type], SDL_KEYDOWN
    jne .other
    mov eax, [event + ev_key_sym]
    cmp eax, SDLK_LEFT
    je .left
    cmp eax, 'p'
    je .pause
```

## SDL_Rect
Not a `%define` but a NASM `struc`: `struc SDL_Rect` with four dword fields.

| Field | Offset |
|---|---|
| `SDL_Rect.x` | 0 |
| `SDL_Rect.y` | 4 |
| `SDL_Rect.w` | 8 |
| `SDL_Rect.h` | 12 |
| `SDL_Rect_size` | 16 (total) |

```nasm
section .data
player: istruc SDL_Rect
          at SDL_Rect.x, dd 10
          at SDL_Rect.y, dd 20
          at SDL_Rect.w, dd 32
          at SDL_Rect.h, dd 32
        iend
section .bss
rects:  resb SDL_Rect_size * 8          ; an array of 8 rectangles
```

## See also
- [[sdl2.inc]]
- [[Recipe - SDL2 Game Loop]]
- [[Example - sdl_demo]]
