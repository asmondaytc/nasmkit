---
tags: [layer]
---
# buf.inc

A growable byte buffer, or string builder: append text, numbers and formatted pieces, and the memory grows by itself; then write it all with one call. It replaces the fixed `resb` output buffers, the "is it full yet?" checks and the cut-off text of [[sprint]].

```nasm
%include "buf.inc"
    buf_str   out, "total: "
    buf_udec  out, rbx
    buf_print out, " (%d%%)\n", r12
    buf_write out, STDOUT
```

## When to use it
- Output made of many pieces: a report, a listing, an HTTP reply, a CSV or JSON file. Build it, then write it with [[buf_write]] (one system call for everything) or, in a long loop, [[buf_flush]] it every 64 KiB.
- Text whose length you do not know in advance: a path put together from parts, a message for a GTK label, a line to send over a socket. [[buf_cstr]] makes it a C string.
- Reading input of unknown size: [[buf_reserve]] room, `read` straight into it, [[buf_commit]] what arrived.
- For a short line printed once, [[print]] is simpler; for text that must fit a fixed array, [[sprint]].

## What it includes and needs
- Includes [[syscalls.inc]] and [[fmt.inc]] (so [[print]], [[or_die]], [[quit]] and the rest of [[io.inc]] come along).
- Runtime: `lib/buf.asm` and, for [[buf_print]], [[nk_vbprint]] in `lib/fmtbuf.asm` (with the formatter of `lib/fmt.asm`); memory from [[heap.inc]]. Linked automatically, no libc.

## The NkBuf struct

A buffer is a 24-byte header you put anywhere: `.bss`, a [[local]], a heap block. All zeros is a valid empty buffer, so one in `.bss` needs no [[buf_init]].

```nasm
section .bss
out:    resb NkBuf_size
```

| Field | Meaning |
|---|---|
| `[B + NkBuf.data]` | address of the bytes (0 before the first append) |
| `[B + NkBuf.len]` | number of bytes in the buffer |
| `[B + NkBuf.cap]` | bytes that fit before it must grow |

The text is **not** NUL-terminated; it is `data`, `len` (print it with `%S`, write it with [[buf_write]]). [[buf_cstr]] adds a NUL when you need one.

## Macros
| Macro | What it does |
|---|---|
| [[buf_init]] `B [, CAP]` | empty buffer, optionally with room reserved |
| [[buf_free]] `B` | release the memory (the buffer is empty and usable again) |
| [[buf_clear]] `B` | `len = 0`, memory kept |
| [[buf_add]] `B, PTR, LEN` | append bytes (pointer + length) |
| [[buf_str]] `B, CSTR` | append a NUL-terminated string |
| [[buf_byte]] `B, BYTE` | append one byte |
| [[buf_udec]] / [[buf_sdec]] `B, N` | append a number in decimal, unsigned / signed |
| [[buf_hex]] `B, N [, W]` | append `0x` and hex digits, like [[print_hex]] |
| [[buf_size]] `B, BYTES` | append a size for people (`4.5 KiB`), like [[fmt_size]] |
| [[buf_print]] `B, FMT, args…` | append formatted text, exactly as [[print]] formats it; `rax` = bytes added |
| [[buf_write]] `B, FD` | write everything (short writes and `EINTR` handled); `rax` = 0 or `-errno` |
| [[buf_flush]] `B, FD` | [[buf_write]], then [[buf_clear]] |
| [[buf_cstr]] `B` | NUL after the text (not counted); `rax` = `data` |
| [[buf_reserve]] `B, N` | room for `N` more bytes; `rax` = where they go |
| [[buf_commit]] `B, N` | count `N` bytes written there |

## A complete program
```nasm
; buf_layer.asm - a report built piece by piece, written with one call
%include "buf.inc"

section .data
names:  dq n1, n2, n3
sizes:  dq 1200, 34, 560000
n1:     db "notes.txt", 0
n2:     db "a.out", 0
n3:     db "photo.jpg", 0

section .bss
out:    resb NkBuf_size

section .text
global _start
_start:
    xor ebx, ebx                    ; row (rbx survives the macros)
    xor r12d, r12d                  ; total
.row:
    mov rax, [sizes + rbx*8]
    add r12, rax
    buf_print out, "%-12s %8d\n", qword [names + rbx*8], rax
    inc rbx
    cmp rbx, 3
    jb .row
    buf_str out, `------------ --------\n`  ; backquotes: \n is a newline
    buf_print out, "%-12s %8d\n", "total", r12
    eprint "%d bytes in one write\n", qword [out + NkBuf.len]
    buf_write out, STDOUT
    or_die "write"
    buf_free out
    sys_exit 0
```
```text
$ ./build/buf_layer
110 bytes in one write
notes.txt        1200
a.out              34
photo.jpg      560000
------------ --------
total          561234
```

## How it works
- **Growing:** when an append does not fit, the block is resized with [[mem_realloc]] to double its capacity (at least 64 bytes, at least what is needed). However small the pieces, building N bytes copies fewer than 2N bytes for the growing.
- **Formatting:** [[buf_print]] uses the formatter of [[print]] and [[sprint]] with the buffer as its output: when the buffer fills up in the middle of a conversion it grows and formatting continues. The text is produced once; nothing is cut, whatever its length.
- **Writing:** [[buf_write]] calls `write` until every byte is out, continuing after short writes (pipes, sockets) and retrying after a signal (`-EINTR`).

## Rules
- **Growing moves the data.** Any append, [[buf_reserve]] and [[buf_cstr]] may move the bytes to a new block. Re-read `[B + NkBuf.data]` after them; never keep an old pointer across an append. (Appending a piece of the buffer to itself with [[buf_add]] is handled.)
- **Out of memory** stops the program with `nasmkit: out of memory (buf)`, exit status 1. A program that builds text does not have to check every append.
- **Not NUL-terminated**: see [[buf_cstr]].
- **Escapes:** [[buf_print]] understands `\n` in a double-quoted format (the formatter translates it), but [[buf_str]] copies text as it is: write `` buf_str out, `line\n` `` with backquotes (NASM translates those) or add the newline with `buf_byte out, 10`.
- **Threads:** one buffer belongs to one thread at a time; different buffers in different threads are fine (the heap locks itself).
- Like all macros, these clobber rax, rcx, rdx, rsi, rdi, r8–r11 ([[buf_print]] also xmm0–xmm7): keep counters and pointers in rbx, r12–r15.

## See also
- [[Recipe - Build Output in a Buffer]]
- [[fmt.inc]], [[heap.inc]], [[vec.inc]] (growable arrays of fixed-size items)
- [[libnasmkit Routines#lib/buf.asm]]
