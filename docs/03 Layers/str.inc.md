---
tags: [layer]
---
# str.inc

String and memory routines: compare, copy safely, search, split, trim, change case, parse numbers, move and fill blocks, and search memory fast with SIMD. No libc needed.

```nasm
%include "str.inc"
    str_eq rbx, cmd_help        ; rax = 1 if equal
    next_token cursor, seps     ; rax = token, rdx = length
```

## When to use it
Any program that reads text: command-line arguments, configuration files, commands typed by a user, lines of a data file. Together with [[file.inc]] (reading files and lines) and [[fmt.inc]] (printing and [[sprint]]) it covers the everyday text work.

## What it includes and needs
- Includes [[syscalls.inc]] and [[io.inc]], so [[strlen]], [[parse_udec]], [[or_die]], [[quit]] and the rest of `io.inc` come with it.
- Runtime: `lib/str.asm` and `lib/memfind.asm` (the memory searches) in `libnasmkit.a`, linked automatically. No system calls are made.

## Macros
| Macro | Does | `rax` (and `rdx`) |
|---|---|---|
| [[str_eq]] `A, B` | equality | 1 / 0 |
| [[str_cmp]] `A, B` | ordering, like `strcmp` | < 0, 0, > 0 |
| [[str_starts]] `S, PREFIX` | prefix test | 1 / 0 |
| [[str_ends]] `S, SUFFIX` | suffix test | 1 / 0 |
| [[str_copy]] `DST, SRC, SIZE` | bounded copy (`strlcpy`) | length of `SRC` |
| [[str_cat]] `DST, SRC, SIZE` | bounded append (`strlcat`) | length of the full result |
| [[str_chr]] `S, CHAR` | find a byte | address or 0 |
| [[str_find]] `S, NEEDLE` | find a string | address or 0 |
| [[str_upper]] `S` / [[str_lower]] `S` | ASCII case, in place | `S` |
| [[str_trim]] `S` | strip blanks (no change to `S`) | start, `rdx` = length |
| [[next_token]] `CURSOR, DELIMS` | next field | start or 0, `rdx` = length |
| [[parse_sdec]] `PTR` | signed decimal | value, `rdx` = end |
| [[parse_hex]] `PTR` | hexadecimal, optional `0x` | value, `rdx` = end |
| [[utf8_decode]] `PTR` | one UTF-8 character | code point (0xFFFD if invalid), `rdx` = bytes |
| [[char_width]] `CP` | terminal columns of a character | 0, 1 or 2 |
| [[str_width]] `S` | terminal columns of a string | columns |
| [[mem_copy]] `DST, SRC, N` | copy bytes, overlap-safe (`memmove`) | `DST` |
| [[mem_set]] `DST, BYTE, N` | fill bytes | `DST` |
| [[mem_eq]] `A, B, N` | compare bytes | 1 / 0 |
| [[mem_find]] `BUF, LEN, NEEDLE, NLEN` | find bytes in memory (`memmem`) | address or 0 |
| [[mem_find_nocase]] `BUF, LEN, NEEDLE, NLEN` | the same, ASCII case ignored | address or 0 |
| [[mem_chr]] `BUF, LEN, BYTE` | first copy of a byte (`memchr`) | address or 0 |
| [[mem_rchr]] `BUF, LEN, BYTE` | last copy of a byte (`memrchr`) | address or 0 |
| [[mem_count]] `BUF, LEN, BYTE` | how many times a byte occurs (lines: 10) | count |

## A complete program
Reading `key = value` settings from text in memory: lines with [[next_token]], a writable copy with [[str_copy]], blanks removed with [[str_trim]], split at `=` with [[str_chr]], names compared with [[str_eq]] and numbers read with [[parse_sdec]]:

```nasm
; str_layer.asm - parse "key = value" settings with str.inc
%include "str.inc"
%include "fmt.inc"

section .data
config: db "width = 80", 10, "# a comment", 10, "  name = demo  ", 10
        db "depth=-3", 10, "bogus line", 10, 0
cstr k_width, "width"
cstr newline, 10

section .bss
cursor: resq 1
line:   resb 64

section .text
global _start
_start:
    lea rax, [config]
    mov [cursor], rax
.next_line:
    next_token cursor, newline  ; one line at a time
    test rax, rax
    jz .done
    inc rdx                     ; room for the NUL
    str_copy line, rax, rdx     ; a writable, NUL-terminated copy
    str_trim line
    cmp byte [rax], '#'
    je .next_line               ; comment
    str_chr line, '='
    test rax, rax
    jz .bad
    mov byte [rax], 0           ; split: "key" and "value"
    lea rbx, [rax + 1]
    str_trim line
    mov r12, rax                ; key
    mov r13, rdx
    mov byte [r12 + r13], 0     ; end the key after its last letter
    str_trim rbx
    mov r14, rax                ; value
    mov r15, rdx
    str_eq r12, k_width
    test rax, rax
    jz .show
    parse_sdec r14
    print "width as a number: %d\n", rax
    jmp .next_line
.show:
    print "%s = [%S]\n", r12, r14, r15
    jmp .next_line
.bad:
    print "skipped: %s\n", line
    jmp .next_line
.done:
    sys_exit 0
```
```text
width as a number: 80
name = [demo]
depth = [-3]
skipped: bogus line
```

## Searching memory
The `str_*` searches ([[str_chr]], [[str_find]]) work on NUL-terminated strings. Data read from a file or a socket is a block with a **length**: it may contain zero bytes, and has no NUL at the end of each line. The `mem_*` searches take an address and a length and never read past it:

| You want | Use |
|---|---|
| where some text (any bytes) first occurs | [[mem_find]]; ignoring ASCII case: [[mem_find_nocase]] |
| where a byte first occurs (the end of a line, a separator) | [[mem_chr]] |
| where it last occurs (the last `/` of a path, the last newline in a buffer) | [[mem_rchr]] |
| how often it occurs (the lines of a file) | [[mem_count]] |

They use SIMD instructions: with AVX2 (most x86-64 CPUs since 2013) they look at 32 bytes per step, otherwise SSE2 (every x86-64 CPU) at 16. Which one is decided once, on the first call ([[cpu_has]]); the results are the same. [[mem_find]] compares the needle's first and last byte at 32 positions at once and looks closer only where both fit, so it is fast on ordinary text even for long needles.

Unlike every other routine in this layer they do **not** keep the vector registers (`xmm0`–`xmm7`, `ymm`), like any System V function: a program that keeps values there across a call must save them.

Typical loops (complete programs in each note): split a buffer into lines with [[mem_chr]] (no copy, no NUL needed: print a line with `%S`), find every occurrence with [[mem_find]] (search on from the find + 1), count lines with `mem_count buf, len, 10`.

## Pitfalls
- **Read-only text.** [[cstr]] strings and anything in `section .rodata` cannot be changed: [[str_upper]], [[str_lower]], [[str_copy]]/[[str_cat]] into them, or writing a zero into them, crashes with `SIGSEGV`. Work on a copy in `.bss`, `.data` or the stack.
- **Addresses, and literals.** Every string parameter is an address. A `"double-quoted"` or backquoted literal becomes one automatically (`str_eq rbx, "quit"`, `next_token cursor, ","`); a `'single-quoted'` literal is a character constant, which is right for [[str_chr]] and wrong where text is expected. See [[How Macro Arguments Are Passed#String literals]].
- **Pointer + length results.** [[str_trim]] and [[next_token]] do not terminate what they return. Print it with `%S`, compare it with [[mem_eq]] (after checking the length), or copy it with [[str_copy]] using `SIZE` = length + 1 (safe for these two, whose pieces lie inside a NUL-terminated string). Lines from [[read_line]] are not inside one: copy them with [[mem_copy]] and add the `0` yourself.
- **No overflow checks** in [[parse_sdec]] and [[parse_hex]]; "no digits" is reported as `rdx` = the start address.
- `rdx` is part of the result for some macros and is overwritten by the next call or print. Move what you need into `rbx`, `r12`–`r15` straight away.

## See also
- [[fmt.inc]], [[file.inc]], [[io.inc]]
- [[Strings - Length vs NUL-terminated]]
- [[libnasmkit Routines]]
