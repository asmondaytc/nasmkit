---
tags: [layer]
---
# ini.inc

Read configuration files in the INI style: `[section]` headers, `key = value` lines, `;` and `#` comments. One call reads and checks the file; then each setting is one lookup, with a default for what the file does not say.

```nasm
%include "ini.inc"
    ini_load "app.conf"
    or_die "app.conf"
    mov rbx, rax
    ini_get_num rbx, "server", "port", 8080
```

## When to use it
- Settings a user edits by hand: a server's port and folder, colors, key bindings, paths. INI is the simplest format people already know (`.desktop` files, `git config`, `php.ini`, `smb.conf`).
- Built-in defaults written as INI text and parsed with [[ini_parse]], so the defaults and the file use the same code.
- Not for nested data (use your own format or JSON) or for files the program writes back (comments and order would be lost).

## What it includes and needs
- Includes [[syscalls.inc]] only; add [[fmt.inc]] to print, [[file.inc]] if you write files.
- Runtime: `lib/ini.asm`, using [[file.inc]] ([[read_file]]), [[map.inc]], [[vec.inc]] and [[heap.inc]]. Linked automatically, no libc.

## Macros
| Macro | What it does |
|---|---|
| [[ini_load]] `PATH` | read and parse a file: `rax` = handle, or `-errno` (`rdx` = 0), or `-EINVAL` with `rdx` = the bad line's number |
| [[ini_parse]] `BUF, LEN` | the same for text in memory (it is copied) |
| [[ini_get]] `H, SEC, KEY` | `rax` = the value string, or 0 |
| [[ini_get_num]] `H, SEC, KEY, DEFAULT` | `rax` = the value as a number (decimal or `0x` hex), or `DEFAULT`; `rdx` = 1 if from the file |
| [[ini_get_bool]] `H, SEC, KEY, DEFAULT` | `rax` = 1 for yes/true/on/1, 0 for no/false/off/0, or `DEFAULT`; `rdx` as above |
| [[ini_count]] `H` | number of keys |
| [[ini_at]] `H, I` | key `I` in file order: `rax` = section, `rdx` = key, `rcx` = value, `r8` = line number |
| [[ini_free]] `H` | release everything |

## The syntax
```ini
; a comment                      # this is one too
name = top level                 ; before any [section]: section ""
[server]
host = localhost
port = 8080                      ; a comment after a value
url  = http://example.org/#top   # '#' inside a word is kept
motd = "  spaces kept; and ; too  "
empty =
```

- Each line is blank, a comment (first non-blank character `;` or `#`), a `[section]` header, or `key = value`. **Anything else is an error**, reported with its line number: a missing `=`, an empty key, `[]`, a `[` without `]`, text after `]` or after a closing quote, an unclosed quote, a NUL byte.
- Whitespace (spaces, tabs, carriage returns) around names and values is removed, so files with CRLF line ends (Windows) read the same. A UTF-8 byte order mark at the start is skipped. The last line needs no newline.
- **Comments after a value:** `;` or `#` starts a comment when it is the first character of the value or follows a space or tab. So `port = 8080 ; note` gives `8080`, but `a;b` and `x#1` stay whole. (Python's `configparser` keeps the whole line unless told otherwise; most hand-written INI files expect this rule.)
- **Quotes:** a value that starts with `"` ends at the next `"`, and the text between is kept exactly: leading and trailing spaces, `;`, `#`. There are no escapes (a quoted value cannot contain `"`). Quotes elsewhere in a value are ordinary characters.
- The first `=` splits key and value, so values may contain `=`. Keys and section names may contain spaces inside (`my key`). An empty value is fine and gives `""`.
- **Names are case-sensitive:** `[Server]` is not `[server]`, `Port` is not `port`. (`configparser` lower-cases keys; here what you write is what you look up.)
- **Repeats:** a key given twice in a section keeps the **later** value (in the place of the first one, for [[ini_at]]); a section given twice is one section.
- Not supported: line continuations, keys without `=`, `:` as a separator, interpolation (`%(name)s`).

## A complete program
```nasm
; ini_layer.asm - settings from a file, with defaults
%include "ini.inc"
%include "file.inc"
%include "fmt.inc"

section .rodata
conf:   db "# demo.conf", 10
        db "[server]", 10
        db "host = 0.0.0.0", 10
        db "port = 8080", 10
        db "[log]", 10
        db "verbose = on", 10
conf_len equ $ - conf

section .text
global _start
_start:
    write_file "/tmp/demo.conf", conf, conf_len
    or_die "write"
    ini_load "/tmp/demo.conf"
    cmp rax, -EINVAL
    je .bad_line
    or_die "/tmp/demo.conf"
    mov rbx, rax                    ; the handle (rbx survives the macros)
    ini_get rbx, "server", "host"
    test rax, rax
    jnz .have_host
    lea rax, [default_host]
.have_host:
    mov r12, rax
    ini_get_num rbx, "server", "port", 80
    mov r13, rax
    ini_get_num rbx, "server", "workers", 4
    mov r14, rax
    ini_get_bool rbx, "log", "verbose", 0
    print "host %s, port %d, %d workers, verbose %d\n", r12, r13, r14, rax
    ini_free rbx
    sys_exit 0
.bad_line:
    eprint "/tmp/demo.conf: line %d: not a [section], key = value or comment\n", rdx
    sys_exit 1

section .rodata
default_host: db "127.0.0.1", 0
```
```text
$ ./build/ini_layer
host 0.0.0.0, port 8080, 4 workers, verbose 1
```

## How it works
The file is read whole, copied once, and parsed line by line. Names and values are cut out of the copy in place (a NUL written after each), so a lookup returns a pointer into it and nothing else is allocated per value. The sections are a [[map.inc|Map]] from name to a Map of that section's keys; each key leads to an entry (section, key, value, line number) in a [[vec.inc|Vec]], which keeps the file order for [[ini_at]]. [[ini_get]] is two hash lookups.

## Rules
- Strings from [[ini_get]] and [[ini_at]] are valid until [[ini_free]].
- `rdx` (the line number after an error, the "from the file" flag) is overwritten by the next macro: save it at once.
- After [[ini_load]] a handle is only read, so several threads may look up values at the same time.
- Out of memory stops the program with a message.
- Macros clobber rax, rcx, rdx, rsi, rdi, r8–r11; [[ini_load]] and [[ini_parse]] also xmm0 and xmm1 (they search with [[mem_chr]]).

## See also
- [[Recipe - Read a Config File]]
- [[file.inc]], [[map.inc]], [[opts.inc]] (command-line options that override the file)
- [[Application - httpd]]: its `-c FILE` settings file, read with [[ini_load]], [[ini_at]] and [[ini_get_bool]]
- [[libnasmkit Routines#lib/ini.asm]]
