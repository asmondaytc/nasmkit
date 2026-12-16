---
tags: [macro, layer/proc]
layer: "[[proc.inc]]"
---
# endproc

End a [[proc]]: emit the shared exit path (restore [[uses]] registers, `leave`, `ret`), fix the frame size, and forget the proc's argument and local names.

## Syntax
```nasm
proc NAME, ...
    ...
endproc
```

## Result
- Emits the exit label that every [[return]] jumps to, then `pop` for each [[uses]] register in reverse order, `leave` and `ret`.
- Defines the frame size the [[proc]] prologue subtracts from `rsp`.
- Removes the argument and [[local]] names: after `endproc`, `a` or `count` are ordinary identifiers again.
- Execution that runs off the end of the body returns with `rax` as it is: the body can leave the result in `rax` and needs no [[return]].

## Registers
- **Clobbers:** `rsp`, `rbp` (restored to the caller's values), the [[uses]] registers (restored)
- **Preserves:** `rax` (the return value) and every other register

## Example
```nasm
; fallthrough.asm - a proc that ends by falling into endproc
%include "proc.inc"
%include "io.inc"

section .text
global _start

proc square, n
    mov rax, [n]
    imul rax, rax
endproc                         ; returns rax

_start:
    invoke square, 12
    print_udec rax
    print_nl
    sys_exit 0
```
```text
144
```

## Notes
- `endproc` checks that every block is closed: `fatal: unclosed .if before endproc`, `fatal: unclosed .while before endproc`, `fatal: unclosed .repeat before endproc`.
- Without an open proc: `fatal: endproc without proc`.
- The body must leave the stack as it found it (every `push` matched by a `pop`) before reaching `endproc` or a [[return]]: the [[uses]] registers are popped from where they were pushed.

## See also
- [[proc]], [[return]], [[uses]], [[local]]
- [[proc.inc]]
