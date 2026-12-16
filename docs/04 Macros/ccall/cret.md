---
tags: [macro, layer/ccall]
layer: "[[ccall.inc]]"
---
# cret

End a function started with [[cfunc]]: restore r15, r14, r13, r12, rbx and rbp, and return to the caller.

## Syntax
```nasm
cfunc NAME
    ...
    mov eax, RESULT
cret
```

## Parameters
None.

## Result
- Returns to the caller. Whatever you left in `rax` (or `xmm0`) is the return value.
- rbx, rbp, r12–r15 get back the values they had when the function was entered.

## Registers
- **Clobbers:** nothing; rbx, rbp, r12–r15 are restored, rsp returns to the caller's value
- **Preserves:** rax, rdx, xmm0 (return values) and every other register

## Example
```nasm
; l_gtk.asm (part) - a GTK "clicked" handler and main, each ended by cret
; void on_clicked(GtkButton *button, gpointer data)
cfunc on_clicked
    ccall g_print, hello
cret

cfunc main
    ccall gtk_init, 0, 0
    ...
    ccall gtk_main
    xor eax, eax            ; main returns 0
cret
```
The complete program is in [[gtk.inc]].

## Notes
- **`rsp` must be back where `cfunc` left it.** `cret` pops five registers and `rbp` from the stack. If you pushed something or reserved locals with `sub rsp, N`, undo it first; `lea rsp, [rbp - 40]` always works. Otherwise the pops pick up the wrong values and `ret` jumps to a garbage address.
- **Set the return value before `cret`**, and after the last `ccall`: a C call overwrites `rax`.
- **GTK event handlers return `gboolean`.** For `button-press-event`, `motion-notify-event`, `scroll-event` and `key-press-event`, `mov eax, TRUE` means "handled, stop"; `FALSE` lets other handlers run. A `draw` handler usually returns `FALSE`. See [[g_signal_connect]].
- Several `cret`s in one function are fine: each is a complete epilogue.

## Under the hood
```nasm
    ; cret  expands to:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
```

## See also
- [[cfunc]]: the matching prologue
- [[ccall]]
- [[Registers and Calling Conventions]]
- [[Stack Alignment]]
