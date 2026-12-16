---
tags: [macro, layer/game]
layer: "[[game.inc]]"
---
# text_width

Measure how wide a string would be in the built-in pixel font, without drawing it.

## Syntax
```nasm
text_width STR, SCALE
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `STR` | NUL-terminated text (`\n` separates lines) | literal, label, register |
| `SCALE` | font pixel size | register, immediate, `qword [mem]` |

## Result
- `rax` = width in pixels of the **longest** line: `(6 × characters − 1) × SCALE`.
- 0 for an empty string.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, and the `xmm` registers (it calls into the library and SDL)
- **Preserves:** rbx, rbp, r12–r15

## Example
From the program in [[text_draw#Example]]:
```nasm
    text_width `two lines,\neach centred`, 2
    print "the longest line at scale 2: %d pixels\n", rax
```
```text
the longest line at scale 2: 142 pixels
```
("each centred" has 12 characters: (6 × 12 − 1) × 2 = 142.)

Right-aligning a text, as Snake does for its best score:
```nasm
    sprint text, 64, "BEST %d", qword [best]
    text_width text, 2
    mov rcx, WIN_W - 10
    sub rcx, rax                    ; x so that the text ends 10 px from the edge
    text_draw qword [renderer], rcx, 8, 2, text
```

## Notes
- The height of `n` lines is `(9n − 2) × SCALE` (7 rows per line, 2 rows between lines).

## Under the hood
`ccall nk_text_width, STR, SCALE`.

## See also
- [[text_draw]], [[text_center]]
- [[game.inc]]
