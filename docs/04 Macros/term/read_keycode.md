---
tags: [macro, layer/term_ansi]
layer: "[[term_ansi.inc]]"
---
# read_keycode

Read one key press and return a single code for it: the byte for ordinary keys, a `TK_*` constant for arrow and editing keys (which the terminal sends as escape sequences of several bytes), 27 for the Esc key alone, -1 at the end of input.

## Syntax
```nasm
read_keycode
```

## Parameters
None. Reads stdin; use it after [[term_raw]].

## Result
| Key | `rax` | Sequences decoded |
|---|---|---|
| ordinary key | its byte, 0 … 255 | (Enter = 10, Tab = 9, Backspace = 127, Ctrl+A … = 1 …) |
| Up / Down / Right / Left | `TK_UP` 0x101 / `TK_DOWN` 0x102 / `TK_RIGHT` 0x103 / `TK_LEFT` 0x104 | `ESC [ A`…`D`, `ESC O A`…`D` |
| Home / End | `TK_HOME` 0x105 / `TK_END` 0x106 | `ESC [ H`/`F`, `ESC O H`/`F`, `ESC [ 1 ~`/`4 ~`, `ESC [ 7 ~`/`8 ~` |
| Insert / Delete | `TK_INSERT` 0x107 / `TK_DELETE` 0x108 | `ESC [ 2 ~` / `ESC [ 3 ~` |
| Page Up / Page Down | `TK_PGUP` 0x109 / `TK_PGDN` 0x10A | `ESC [ 5 ~` / `ESC [ 6 ~` |
| Esc alone | `TK_ESC` = 27 | an ESC with nothing after it within 30 ms |
| end of input | -1 | |

The `TK_*` constants are defined in [[term_ansi.inc]]; they are all above 255, so they never collide with a byte.

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; keys.asm - name the keys pressed, until q
%include "term_ansi.inc"
%include "fmt.inc"

section .text
global _start
_start:
    term_raw
    or_die "term_raw"
.key:
    read_keycode
    mov rbx, rax
    cmp rbx, 'q'
    je .done
    cmp rbx, -1
    je .done
    cmp rbx, TK_UP
    je .up
    cmp rbx, TK_DOWN
    je .down
    cmp rbx, TK_DELETE
    je .del
    cmp rbx, TK_ESC
    je .esc
    print "byte %d\n", rbx
    jmp .key
.up:  print "Up\n"
      jmp .key
.down: print "Down\n"
      jmp .key
.del: print "Delete\n"
      jmp .key
.esc: print "Esc\n"
      jmp .key
.done:
    term_restore
    sys_exit 0
```
Pressing `a`, Up, Down, Delete, Esc, then `q`:
```text
byte 97
Up
Down
Delete
Esc
```

## Notes
- **Esc alone vs. a sequence.** Arrow keys start with the same byte (27) as the Esc key. After a 27, `read_keycode` waits up to 30 ms for more bytes (with [[sys_poll]]): none means the Esc key itself. Over a slow remote connection a sequence can arrive split and be misread as Esc plus letters; locally it does not happen.
- Esc followed quickly by another key (Alt+key in many terminals) returns 27, and the following byte is **consumed**.
- Sequences it does not know (function keys, keys with Ctrl/Shift such as `ESC [ 1 ; 5 C`) are skipped completely and it waits for the next key, so they never show up as stray letters.
- Needs [[term_raw]]: in normal (line) mode nothing arrives until Enter.
- For plain bytes, [[read_key]] is enough; for typed text use [[term_read_line]].

## Under the hood
[[read_key]] for each byte; after a 27, `poll` with a 30 ms timeout, then a small state machine for `ESC [`, `ESC O` and `ESC [ number ~`.

## See also
- [[read_key]], [[term_read_line]], [[term_raw]]
- [[Recipe - Interactive Terminal Program]], [[Application - todo]]
