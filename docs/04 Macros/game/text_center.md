---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# text_center

Draw a string with the built-in pixel font with **every line centred** on `X`: the usual way to put "GAME OVER" in the middle of the window.

## Syntax
```nasm
text_center REN, X, Y, SCALE, STR
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `REN` | the `SDL_Renderer*` | register, `qword [mem]` |
| `X` | the horizontal centre of each line, in pixels (`WIN_W / 2` for the window's middle) | register, immediate, `qword [mem]` |
| `Y` | top of the first line | register, immediate, `qword [mem]` |
| `SCALE` | font pixel size | register, immediate, `qword [mem]` |
| `STR` | NUL-terminated text, `\n` between lines | literal, label, register |

## Result
- Each line starts at `X − width/2`, where `width = (6 × characters − 1) × SCALE`, so lines of different lengths are each centred.
- `rax` = width of the longest line in pixels.
- Colour, scale and line spacing as for [[text_draw]].

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
From the program in [[text_draw#Example]]:
```nasm
    invoke SDL_SetRenderDrawColor, r12, 240, 200, 70, 255
    text_center r12, 240, 16, 6, "LEVEL 3"      ; centred on x = 240
    print "LEVEL 3 at scale 6 is %d pixels wide\n", rax
    ...
    text_center r12, 240, 150, 2, `two lines,\neach centred`
```
```text
LEVEL 3 at scale 6 is 246 pixels wide
```
In the picture, "LEVEL 3" runs from x = 117 to 363 (240 − 246/2 = 117), and the two short lines are each centred on 240.

## Notes
- Half the width is rounded down, so a line can sit half a font pixel left of the exact centre.
- The games use it for every message: `text_center qword [renderer], WIN_W / 2, 200, 8, "GAME OVER"` ([[Application - snake]], [[Application - breakout]]).

## Under the hood
`ccall nk_text_draw, REN, X, Y, SCALE, STR, 1` (1 = centre each line).

## See also
- [[text_draw]], [[text_width]]
- [[game.inc]]
