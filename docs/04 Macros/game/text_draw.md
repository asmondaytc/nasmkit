---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# text_draw

Draw a string with nasmkit's built-in 5×7 pixel font, left edge at `X`, in the renderer's current draw colour.

## Syntax
```nasm
text_draw REN, X, Y, SCALE, STR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `REN` | the `SDL_Renderer*` to draw with | register, `qword [mem]` |
| `X`, `Y` | top-left corner of the first character, in pixels | register, immediate, `qword [mem]` |
| `SCALE` | size: each font pixel becomes a `SCALE`×`SCALE` square (1 = 5×7 pixels) | register, immediate, `qword [mem]` |
| `STR` | NUL-terminated text; `\n` starts a new line | literal (`"GAME OVER"`, `` `a\nb` ``), label, register |

## Result
- The text is drawn with `SDL_RenderFillRect` in the colour last set with `SDL_SetRenderDrawColor`.
- `rax` = width in pixels of the longest line (the same as [[text_width]]).
- Each character takes `6 × SCALE` pixels across (5 + 1 space), each line `9 × SCALE` down (7 + 2 space). The last character has no space after it, so one line of `n` characters is `(6n − 1) × SCALE` wide.
- Bytes outside printable ASCII (32–126), including tabs and every byte of a UTF-8 character, are drawn as `?`.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
```nasm
; text.asm - game.inc text drawn into a picture (no window needed)
%include "proc.inc"
%include "game.inc"
%include "fmt.inc"

section .bss
line: resb 64

section .text
global main

proc main
    uses rbx, r12
    invoke SDL_Init, 0
    invoke SDL_CreateRGBSurfaceWithFormat, 0, 480, 220, 32, SDL_PIXELFORMAT_RGB888
    mov rbx, rax                                ; the picture
    invoke SDL_CreateSoftwareRenderer, rbx
    mov r12, rax                                ; a renderer that draws into it
    invoke SDL_SetRenderDrawColor, r12, 16, 18, 28, 255
    invoke SDL_RenderClear, r12

    invoke SDL_SetRenderDrawColor, r12, 240, 200, 70, 255
    text_center r12, 240, 16, 6, "LEVEL 3"      ; centred on x = 240
    print "LEVEL 3 at scale 6 is %d pixels wide\n", rax

    invoke SDL_SetRenderDrawColor, r12, 230, 230, 240, 255
    sprint line, 64, "SCORE %d", 1250
    text_draw r12, 16, 90, 3, line              ; left edge at x = 16
    print "%s at scale 3 is %d pixels wide\n", line, rax

    invoke SDL_SetRenderDrawColor, r12, 130, 140, 170, 255
    text_center r12, 240, 150, 2, `two lines,\neach centred`
    text_width `two lines,\neach centred`, 2
    print "the longest line at scale 2: %d pixels\n", rax

    invoke SDL_RenderPresent, r12
    invoke SDL_RWFromFile, "text.bmp", "wb"
    invoke SDL_SaveBMP_RW, rbx, rax, 1
    invoke SDL_DestroyRenderer, r12
    invoke SDL_FreeSurface, rbx
    invoke SDL_Quit
    return 0
endproc
```
```text
LEVEL 3 at scale 6 is 246 pixels wide
SCORE 1250 at scale 3 is 177 pixels wide
the longest line at scale 2: 142 pixels
```
The picture it writes:

![text drawn with game.inc](../../attachments/game-text.png)

## Notes
- **Set the colour first.** `text_draw` has no colour parameter; it uses the renderer's draw colour, like `SDL_RenderFillRect`. Alpha works when the blend mode is `SDL_BLENDMODE_BLEND`.
- **Numbers:** format them into a buffer with [[sprint]] and draw the buffer (the example's `SCORE 1250`).
- Each row of a character is drawn as runs of lit pixels, one rectangle per run, so a line costs at most a few rectangles per character: cheap enough to redraw every frame.
- A string literal is stored in `.rodata` for you ([[How Macro Arguments Are Passed#String literals]]); escapes such as `\n` need backquotes: `` `line 1\nline 2` ``.
- The font is made from text pictures in `tools/mkfont.py`; see [[game.inc#The font]].

## Under the hood
`ccall nk_text_draw, REN, X, Y, SCALE, STR, 0` (the last argument 0 = left-aligned). See [[libnasmkit Routines#nk_text_draw]].

## See also
- [[text_center]]: centred lines
- [[text_width]]: measure without drawing
- [[sprint]]: numbers into text
- [[game.inc]], [[sdl2.inc]]
