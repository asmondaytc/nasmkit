---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# read_key

Read one byte from stdin and return it in `rax`. After [[term_raw]], that is one key press, without waiting for Enter.

## Syntax
```nasm
read_key
```

## Parameters
None. It always reads fd 0 (stdin).

## Result
- `rax` = the byte, 0–255 (zero-extended).
- `rax` = -1 at end of input or on any read error. The two are not told apart.

## Registers
- **Clobbers:** rax (result), rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
Print the byte codes of the keys pressed, until `q`:
```nasm
; show the byte codes of each key, until q
%include "syscalls.inc"
%include "term_ansi.inc"

section .text
global _start
_start:
    term_raw                    ; key at a time, no echo
    print_lit "press keys, q quits", 10
.key:
    read_key
    test rax, rax
    js .done                    ; -1: end of input or error
    cmp rax, 'q'
    je .done
    mov rbx, rax
    print_udec rbx
    cmp rbx, 27                 ; ESC: an arrow or function key may follow
    jne .sp
    print_lit "(ESC)"
.sp:
    print_lit " "
    jmp .key
.done:
    print_nl
    term_restore                ; always undo term_raw
    sys_exit 0
```
Run in a terminal, pressing `a`, `b`, the Up arrow and Enter, then `q`:
```text
press keys, q quits
97 98 27(ESC) 91 65 10 
```

## Notes
- **One byte, not one key.** Most keys are one byte, but special keys send a sequence starting with ESC (27):

  | Key | Bytes | As text |
  |---|---|---|
  | Up | 27 91 65 | `ESC [ A` |
  | Down | 27 91 66 | `ESC [ B` |
  | Right | 27 91 67 | `ESC [ C` |
  | Left | 27 91 68 | `ESC [ D` |
  | Home / End | 27 91 72 / 27 91 70 | `ESC [ H` / `ESC [ F` |
  | Delete | 27 91 51 126 | `ESC [ 3 ~` |

  When you read 27, call `read_key` twice more to get `[` and the letter. A lone Esc key press is also 27 with nothing after it; telling the two apart needs a timeout (for example [[sys_poll]] on fd 0), which `read_key` does not do. [[read_keycode]] does all this: one code per key, Esc alone told apart. Some terminals send `ESC O A` instead of `ESC [ A` in "application cursor" mode.
- **Enter** arrives as 10, because [[term_raw]] leaves `ICRNL` on. Backspace is usually 127. Ctrl-letter gives 1–26 (Ctrl-A = 1), except those the terminal still handles: Ctrl-C, Ctrl-Z, Ctrl-\\, Ctrl-S, Ctrl-Q.
- **UTF-8:** a non-ASCII character arrives as 2–4 bytes.
- Without [[term_raw]], the terminal is line-buffered: the first `read_key` waits for Enter, then the following calls return the rest of the line one byte at a time.
- Test with `test rax, rax` / `js` for the -1. Do not use [[jerr]]: -1 is in its range, but the real errno is lost.
- One system call per byte. For bulk input use [[sys_read]] or [[read_line]].
- Ctrl-D in raw mode is byte 4, not end of input, because `ICANON` is off.

## Under the hood
```nasm
    call nk_read_key      ; read(0, buf, 1); rax = byte, or -1 if read did not return 1
```
See [[nk_read_key]].

## See also
- [[read_keycode]], [[term_raw]], [[term_restore]]
- [[sys_read]], [[sys_poll]]
- [[Recipe - Interactive Terminal Program]]
- [[Example - ansi_demo]]
- [[term_ansi.inc]]
