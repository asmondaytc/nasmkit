---
tags: [recipe, layer/buf]
---
# Recipe - Build Output in a Buffer

**Goal:** produce a lot of output, or output made of many small pieces, without a fixed-size array that can overflow and without one system call per piece.

Ingredients: an [[buf.inc|NkBuf]] (`resb NkBuf_size` in `.bss`), the append macros ([[buf_str]], [[buf_byte]], [[buf_add]], [[buf_print]]), and [[buf_flush]] to write it out in big pieces.

## The pattern

```nasm
section .bss
out:    resb NkBuf_size             ; all zeros: an empty buffer
...
    buf_print out, "%s: %d\n", rbx, r12      ; append, as often as you like
    .if qword [out + NkBuf.len] u>= 65536
        buf_flush out, STDOUT                ; write 64 KiB at a time
    .endif
...
    buf_flush out, STDOUT                    ; the rest, before exiting
```

- Appending never fails and never cuts: the buffer grows (doubling) as needed. Out of memory ends the program with a message.
- Flushing at a size keeps memory small and makes few, large `write` calls. Without the size check the whole output is built in memory and written once at the end, which is right for small outputs or when nothing may appear unless everything worked.
- [[buf_write]] and [[buf_flush]] handle short writes and signals; `rax` = 0 or `-errno`.

## The program

`jsonlines` reads text on stdin and writes it as a JSON array of strings, escaping `"`, `\` and control characters. Every character goes through the buffer one at a time; output is written in 64 KiB pieces.

```nasm
; jsonlines.asm - read text on stdin, write it as a JSON array of strings
;   usage: jsonlines < file
%include "buf.inc"
%include "file.inc"

section .bss
rd:     resb NkReader_size
out:    resb NkBuf_size

section .text
global _start

; put_json(ptr, len) - one line as a JSON string: quotes, escapes
proc put_json, ptr, len
    uses rbx, r12, r13
    mov rbx, [ptr]
    mov r12, [len]
    buf_byte out, '"'
    .while r12 > 0
        movzx r13d, byte [rbx]          ; r13: kept across the macros
        .if r13 == '"' || r13 == '\'
            buf_byte out, '\'           ; escape it: a backslash first
            buf_byte out, r13
        .elseif r13 u< 32
            buf_print out, "\\u%04x", r13   ; control characters as \u00XX
        .else
            buf_byte out, r13
        .endif
        inc rbx
        dec r12
    .endw
    buf_byte out, '"'
endproc

_start:
    reader_init rd, STDIN
    buf_str out, "["
    xor r12d, r12d                      ; lines so far
.line:
    read_line rd
    test rax, rax
    jz .end
    jerr .error
    mov rbx, rax
    mov r13, rdx
    .if r12 > 0
        buf_str out, `,\n `
    .endif
    invoke put_json, rbx, r13
    inc r12
    .if qword [out + NkBuf.len] u>= 65536
        buf_flush out, STDOUT           ; big outputs go out in 64 KiB pieces
        or_die "write"
    .endif
    jmp .line
.end:
    buf_str out, `]\n`
    buf_flush out, STDOUT
    or_die "write"
    buf_free out
    sys_exit 0
.error:
    die "read"
```
```text
$ printf 'plain line\nsay "hi"\nback\\slash\ttab\n' | ./build/jsonlines
["plain line",
 "say \"hi\"",
 "back\\slash\u0009tab"]
```

With 200000 lines (`seq 1 200000 | ./build/jsonlines`) the 2.1 MB of output go out in about 32 `write` calls of 64 KiB each.

## Step by step
1. **The buffer** is a `resb NkBuf_size` in `.bss`: all zeros is an empty buffer, so there is no `buf_init`.
2. **Escaping** looks at each byte: `"` and `\` get a backslash before them ([[buf_byte]] twice), control characters become `\u00XX` through [[buf_print]] (the format's `\\u` is a backslash and a `u`), everything else is copied.
3. **Keep values in callee-saved registers.** Every macro clobbers rax, rcx, rdx, rsi, rdi, r8–r11, so the byte lives in `r13` (declared with [[uses]]), not in `al`.
4. **Flush** when 64 KiB have collected, and once more at the end. [[or_die]] reports a failed write (a full disk).
5. **Free** the buffer at the end (not needed just before exiting, but a good habit in code that may become a routine).

## Variations
- **Everything at once:** drop the size check; one [[buf_write]] at the end. Good for a report that must not be half-written.
- **Numbers and sizes:** [[buf_udec]], [[buf_sdec]], [[buf_hex]] append numbers without a format string; [[buf_size]] appends a byte count for people (`4.5 KiB`), the text of [[fmt_size]].
- **A C string** for a system call: build a path with [[buf_str]] and [[buf_udec]], then `buf_cstr` returns a NUL-terminated pointer ([[buf_cstr]]).
- **Reading** input of unknown size works the same way in reverse: [[buf_reserve]] room, `read` into it, [[buf_commit]] what arrived ([[buf_reserve#Example|example]]).
- **One buffer per line or reply:** [[buf_clear]] it before each use; after the first few rounds it never touches the heap again.

## Pitfalls
- **The data moves when the buffer grows.** Do not keep `[out + NkBuf.data]` in a register across an append; read it again.
- **The text is not NUL-terminated**: print it with `%S` and the length, or call [[buf_cstr]].
- **`\n` in [[buf_str]]** needs a backquoted literal (`` `line\n` ``): double quotes in NASM do not translate escapes, only [[buf_print]]'s formatter does.
- **Comments ending in a backslash.** NASM joins a line ending in `\` with the next one, even inside a comment: `; quote " and \` at the end of a line swallows the following instruction.
- **Exiting without a flush** loses what is still in the buffer.

## See also
- [[buf.inc]], [[fmt.inc]] (print and sprint), [[Recipe - Read a File Line by Line]]
