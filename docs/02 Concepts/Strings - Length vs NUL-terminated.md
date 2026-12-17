---
tags: [concept, strings]
---
# Strings - Length vs NUL-terminated

There are two ways to represent a string in memory, and nasmkit uses both:

- **Pointer + length**: the address of the first byte and a byte count, in two registers. The bytes can be anything, including 0. System calls work this way: `write(fd, buf, count)`, `read`, `send`.
- **NUL-terminated** (a "C string"): only the address; the string ends at the first byte with value 0. Paths for system calls (`open`, `mkdir`, `execve`), every C library function, `argv` and the environment work this way.

| Macro or call | Wants |
|---|---|
| [[sys_write]], [[sys_read]], [[sys_send]], [[sys_recv]], [[write_file]] | pointer + length |
| [[print_lit]], [[eprint_lit]] | a literal in the source: defines the bytes, knows the length |
| [[print_cstr]], [[eprint_cstr]], [[strlen]], [[parse_udec]] | NUL-terminated |
| [[sys_open]], [[sys_stat]], [[sys_mkdir]], [[sys_unlink]], [[read_file]], every other path argument | NUL-terminated |
| [[ccall]] to a C function taking `const char *` | NUL-terminated |
| [[next_line]], [[read_line]] results | pointer + length (`rax`, `rdx`) |
| [[str_eq]], [[str_find]], [[str_copy]] and the other `str_*` macros, [[map_get]], [[path_join]], [[glob_match]] | NUL-terminated |
| [[mem_find]], [[mem_chr]], [[mem_eq]] and the other `mem_*` macros, [[map_getn]] and the other `n` forms, [[buf_add]], [[regex_search]] | pointer + length |
| [[print]], [[sprint]], [[buf_print]] | `%s` takes a NUL-terminated string, `%S` a pointer and a length (two arguments) |

## Defining strings

```nasm
section .rodata
plain:      db "pointer + length", 10   ; no terminator
plain_len   equ $ - plain               ; the assembler counts the bytes
cstr both, "cstr gives you both"       ; NUL-terminated, and both_len
```

- `db` lays down bytes. `$` is the current address, so `$ - plain` right after the string is its length. The `equ` must come **immediately** after the `db`, before anything else is defined.
- [[cstr]] `NAME, ...` defines `NAME` as the address of the bytes, puts a 0 after them, and `NAME_len` = the length **without** the 0. It switches to `.rodata` and back by itself, so it may be written anywhere, even in the middle of code. The resulting string works with both kinds of call.

All three of these produce the same bytes:

```nasm
; esc.asm - three ways to write the same bytes
%include "io.inc"

section .text
global _start
_start:
    print_lit "tab:", 9, "x", 10        ; numbers for control bytes
    print_lit `tab:\tx\n`               ; backquotes understand C escapes
    print_lit 'single quotes: "ok"', 10 ; '...' and "..." are the same
    print_lit "caf", 0xc3, 0xa9, 10     ; UTF-8 for "café", byte by byte
    print_lit "café", 10                ; or typed directly in a UTF-8 file
    sys_exit 0
```

```text
$ ./build/esc | cat -A
tab:^Ix$
tab:^Ix$
single quotes: "ok"$
cafM-CM-)$
cafM-CM-)$
```

(`cat -A` shows a tab as `^I`, a line end as `$`, and the two UTF-8 bytes of `é` as `M-CM-)`.) In `"..."` and `'...'` a backslash is an ordinary character; only backquoted strings interpret `\n`, `\t`, `\0`, `\xNN` and friends.

Lengths are always in **bytes**. `"café"` is 5 bytes, not 4 characters.

## Using both kinds

```nasm
; strs.asm - pointer + length strings and NUL-terminated strings
%include "io.inc"

section .rodata
plain:      db "pointer + length", 10   ; no terminator
plain_len   equ $ - plain
cstr both, "cstr gives you both"       ; NUL-terminated, and both_len

section .text
global _start
_start:
    sys_write STDOUT, plain, plain_len  ; syscalls want pointer + length

    print_cstr both                     ; io.inc wants a NUL-terminated string
    print_nl

    print_lit "both_len = "
    print_udec both_len                 ; 19: the NUL is not counted
    print_nl

    strlen both                         ; measure at run time
    mov rbx, rax
    print_lit "strlen(both) = "
    print_udec rbx
    print_nl

    mov rbx, [rsp + 8]                  ; argv[0]: NUL-terminated, from the kernel
    strlen rbx
    sys_write STDOUT, rbx, rax          ; turn it into pointer + length
    print_nl
    sys_exit 0
```

```text
pointer + length
cstr gives you both
both_len = 19
strlen(both) = 19
./build/strs
```

## Converting

**NUL-terminated → pointer + length:** [[strlen]] gives the length in `rax` (last part of the program above).

**Pointer + length → NUL-terminated:** write a 0 byte after the last character. That needs one byte of room, which is why the buffer below is read with `255` for a 256-byte buffer:

```nasm
; term0.asm - read a line from stdin and use it as a NUL-terminated string
%include "io.inc"

section .bss
buf:    resb 256

section .text
global _start
_start:
    sys_read STDIN, buf, 255    ; leave room for the terminator
    jerr .fail
    mov rbx, rax                ; length read
    test rbx, rbx
    jz .fail                    ; nothing read
    lea rdi, [buf]
    cmp byte [rdi + rbx - 1], 10
    jne .term
    dec rbx                     ; drop the newline
.term:
    mov byte [rdi + rbx], 0     ; terminate: now buf is a C string
    print_lit "hello, "
    print_cstr buf
    print_lit "!", 10
    sys_exit 0
.fail:
    fail "no input"
```

```text
$ echo "Ada" | ./build/term0
hello, Ada!
```

[[read_file]] does this for you: its buffer always has a 0 after the data, so the result can be used both ways (`rax` = pointer, `rdx` = size). Lines from [[next_line]] or [[read_line]] are **not** terminated; they are pointer + length inside a larger buffer.

## Mistakes and what they look like

| Mistake | Symptom |
|---|---|
| `print_cstr` on a `db` string without a 0 | prints the string, then the following data, up to some 0 byte |
| a path defined with `db "file.txt"` (no 0) passed to `sys_open` | `-ENOENT`, or it opens a different name made of the path plus whatever bytes follow |
| `msg_len equ $ - msg` placed after other data | the length includes that data |
| a `cstr`'s `_len` used where the 0 is wanted (or the other way round) | one byte too few or too many |
| passing a pointer + length string to `printf` | `printf` reads up to the next 0 |
| `x/s &label` in gdb on a `db` string | gdb shows extra characters after the string, for the same reason; see [[Debugging with edb and gdb#Inspecting memory]] |

## See also
- [[cstr]], [[print_lit]], [[print_cstr]], [[strlen]]
- [[Sections and Data]]
- [[Linux System Calls]]
- [[Recipe - Read a File Line by Line]]
