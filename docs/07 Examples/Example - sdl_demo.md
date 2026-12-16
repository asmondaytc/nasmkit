---
tags: [example, layer/sdl2, layer/ccall]
source: examples/sdl_demo.asm
---
# Example - sdl_demo

An SDL2 window with a yellow square bouncing off the edges. Esc or the window's close button quits. It is the skeleton of a game: an event loop, an update step, drawing, and a delay per frame.

**Shows:** SDL initialisation and clean-up, error reporting with `SDL_GetError` and `printf`, a static `SDL_Rect` built with `istruc`, polling events into a 56-byte buffer, reading event fields by offset, the renderer drawing calls, [[ccall]] with a line continuation.

## Build and run

```sh
make run-sdl_demo
# or
tools/nkbuild examples/sdl_demo.asm && examples/build/sdl_demo
```

`nkbuild` sees `%include "sdl2.inc"` and links with `gcc -no-pie ... -lSDL2` ([[Building with nkbuild#Linking rules]]). F5 in Lite XL opens the 640 x 480 window. The program prints nothing unless SDL fails:

```text
$ SDL_VIDEODRIVER=nonesuch examples/build/sdl_demo; echo "exit=$?"
SDL error: nonesuch not available
exit=1
```

With `SDL_VIDEODRIVER=dummy`, SDL runs without opening a window; the test suite uses that to check the program starts and keeps running ([[Running the Tests]]).

## The source

```nasm
; sdl_demo.asm - SDL2 window with a bouncing square. Esc or close quits.

%include "sdl2.inc"

%define WIN_W 640
%define WIN_H 480
%define SIZE  48

section .rodata
cstr win_title, "nasmkit + SDL2"
cstr err_fmt,   "SDL error: %s", 10
extern printf

section .data
box:  istruc SDL_Rect
        at SDL_Rect.x, dd 40
        at SDL_Rect.y, dd 60
        at SDL_Rect.w, dd SIZE
        at SDL_Rect.h, dd SIZE
      iend
dx_:  dd 4
dy_:  dd 3

section .bss
event:  resb SDL_EVENT_SIZE

section .text
global main

cfunc main
    ccall SDL_Init, SDL_INIT_VIDEO
    test eax, eax
    jnz .fail

    ccall SDL_CreateWindow, win_title, SDL_WINDOWPOS_CENTERED, \
          SDL_WINDOWPOS_CENTERED, WIN_W, WIN_H, SDL_WINDOW_SHOWN
    test rax, rax
    jz .fail
    mov r12, rax                                    ; r12 = window

    ccall SDL_CreateRenderer, r12, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    test rax, rax
    jz .fail
    mov r13, rax                                    ; r13 = renderer

.frame:
    ; --- events ---
.poll:
    ccall SDL_PollEvent, event
    test eax, eax
    jz .update
    mov eax, [event + ev_type]
    cmp eax, SDL_QUIT
    je .quit
    cmp eax, SDL_KEYDOWN
    jne .poll
    cmp dword [event + ev_key_sym], SDLK_ESCAPE
    je .quit
    jmp .poll

    ; --- move & bounce ---
.update:
    mov eax, [box + SDL_Rect.x]
    add eax, [dx_]
    mov [box + SDL_Rect.x], eax
    cmp eax, 0
    jle .flip_x
    cmp eax, WIN_W - SIZE
    jl .y
.flip_x:
    neg dword [dx_]
.y:
    mov eax, [box + SDL_Rect.y]
    add eax, [dy_]
    mov [box + SDL_Rect.y], eax
    cmp eax, 0
    jle .flip_y
    cmp eax, WIN_H - SIZE
    jl .draw
.flip_y:
    neg dword [dy_]

    ; --- draw ---
.draw:
    ccall SDL_SetRenderDrawColor, r13, 20, 24, 40, 255
    ccall SDL_RenderClear, r13
    ccall SDL_SetRenderDrawColor, r13, 250, 190, 40, 255
    ccall SDL_RenderFillRect, r13, box
    ccall SDL_RenderPresent, r13
    ccall SDL_Delay, 16
    jmp .frame

.quit:
    ccall SDL_DestroyRenderer, r13
    ccall SDL_DestroyWindow, r12
    ccall SDL_Quit
    xor eax, eax
    jmp .ret

.fail:
    ccall SDL_GetError
    ccall printf, err_fmt, rax
    ccall SDL_Quit
    mov eax, 1
.ret:
cret
```

## Walkthrough

### Data
`box` is an `SDL_Rect` (four `int`s: x, y, w, h) laid out with NASM's `istruc`/`at`/`iend`, using the `SDL_Rect` structure from [[sdl2.inc]]. The fields are dwords, so the code reads and writes them through 32-bit registers (`eax`). `dx_` and `dy_` are the velocity in pixels per frame; the trailing underscore avoids a clash with the register name `dx`. `event` is a buffer the size of an `SDL_Event` union (56 bytes).

`extern printf` declares a libc function; libc is linked because this is a `main` program.

### Initialisation and errors
`SDL_Init` returns 0 on success, so `jnz .fail`. `SDL_CreateWindow` and `SDL_CreateRenderer` return pointers, 0 on failure, so `test rax, rax` / `jz .fail`. At `.fail`, `SDL_GetError` returns a C string describing the last error and `printf` prints it. `printf` is variadic; [[ccall]] sets `al = 0` so this is safe ([[Recipe - Call Any C Function]]).

The `SDL_CreateWindow` call has six arguments and does not fit on one line: a backslash at the end of a line continues it, as in C.

### The renderer
`SDL_CreateRenderer(window, -1, flags)` picks the first driver that supports the flags. `SDL_RENDERER_PRESENTVSYNC` makes `SDL_RenderPresent` wait for the screen refresh, which also limits the frame rate. The window goes into `r12` and the renderer into `r13`: callee-saved, so they survive all the SDL calls, and [[cfunc]] saved the caller's values.

### Events
`SDL_PollEvent(&event)` copies the next waiting event into the buffer and returns 1, or returns 0 when the queue is empty. The loop drains all waiting events every frame. The event type is the dword at offset `ev_type` (0); for key events, the key symbol is the dword at `ev_key_sym` (20). `SDL_QUIT` arrives when the window is closed. The constants are in [[SDL2 Constants]].

### Update
Each frame adds the velocity to the position and flips the sign of the velocity (`neg`) when the square reaches an edge. `jle` and `jl` are signed comparisons, correct for positions that may go below 0.

### Drawing
`SDL_SetRenderDrawColor(renderer, r, g, b, a)` sets the colour for the following calls. `SDL_RenderClear` fills the whole target, `SDL_RenderFillRect` fills the rectangle given by a pointer to an `SDL_Rect` (here the label `box`), and `SDL_RenderPresent` shows the finished frame. `SDL_Delay(16)` waits 16 ms, about 60 frames per second when vsync is not available.

### Clean-up
Destroy in reverse order of creation, then `SDL_Quit`. `main` returns 0 (or 1 after a failure) in `eax`; [[cret]] restores the saved registers and returns to the C runtime, which exits with that status.

## Things to try

1. Steer the square with the arrow keys (`SDLK_LEFT` etc. are in [[sdl2.inc]]), or read the keyboard state every frame: [[Recipe - SDL2 Game Loop]].
2. Change colour at every bounce: keep r, g and b in three `dq` variables, change them at each flip, and pass them as `qword [red]` etc. to `SDL_SetRenderDrawColor`.
3. Draw an outline around the window with `SDL_RenderDrawRect`.
4. Make the window resizable (`SDL_WINDOW_SHOWN | SDL_WINDOW_RESIZABLE`). The bounce limits are constants; what goes wrong, and how would you fix it?
5. Add a second square with its own `SDL_Rect` and velocity. Turn the update code into a subroutine that takes a pointer to a record of x, y, dx, dy.

## See also
- [[sdl2.inc]]
- [[Recipe - SDL2 Game Loop]]: frame timing, held keys, outlines
- [[SDL2 Constants]]
- [[Example - paint]]: graphics with GTK and Cairo instead
