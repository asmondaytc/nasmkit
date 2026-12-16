---
tags: [macro, layer/dir]
layer: "[[dir.inc]]"
---
# glob_match

Does a string match a shell wildcard pattern such as `*.asm` or `[a-c]?.txt`? `rax` = 1 or 0 (C's `fnmatch(PATTERN, S, 0)`).

## Syntax
```nasm
glob_match PATTERN, S
```

## Parameters
| Parameter | Meaning | Accepted forms |
|---|---|---|
| `PATTERN` | address of the pattern | label, register, `qword [mem]`, `"literal"` |
| `S` | address of the string to test, usually a file name | label, register, `qword [mem]`, `"literal"` |

## Result
- `rax` = 1 if all of `S` matches all of `PATTERN`, else 0.

| In `PATTERN` | Matches |
|---|---|
| `*` | any text, also empty |
| `?` | exactly one byte |
| `[abc]`, `[a-z]`, `[a-cx-z_]` | one byte from the set (ranges by byte value) |
| `[!abc]`, `[^abc]` | one byte not in the set |
| `\x` | the character `x` itself (`\*` is a star, `\\` a backslash) |
| anything else | itself |

## Registers
- **Clobbers:** rax, rcx, rdx, rsi, rdi, r8–r11, flags
- **Preserves:** rbx, rbp, r12–r15, rsp

## Example
```nasm
; glob_match.asm - shell patterns against names
%include "dir.inc"
%include "fmt.inc"

section .text
global _start

proc try, pattern, name
    glob_match qword [pattern], qword [name]
    .if rax
        print "%-10s %-14s yes\n", qword [pattern], qword [name]
    .else
        print "%-10s %-14s no\n", qword [pattern], qword [name]
    .endif
endproc

_start:
    invoke try, "*.asm", "main.asm"
    invoke try, "*.asm", "main.asm.bak"
    invoke try, "*.asm", ".hidden.asm"
    invoke try, "?.c", "a.c"
    invoke try, "?.c", "ab.c"
    invoke try, "[a-c]*", "build"
    invoke try, "[!a-c]*", "build"
    invoke try, "v[0-9].*", "v2.txt"
    invoke try, "\*", "*"
    invoke try, "\*", "x"
    invoke try, "*", "dir/file"
    sys_exit 0
```
```text
*.asm      main.asm       yes
*.asm      main.asm.bak   no
*.asm      .hidden.asm    yes
?.c        a.c            yes
?.c        ab.c           no
[a-c]*     build          yes
[!a-c]*    build          no
v[0-9].*   v2.txt         yes
\*         *              yes
\*         x              no
*          dir/file       yes
```

## Notes
- **The rules are those of `fnmatch(3)` with no flags**, which is what `find -name` and the shell use for a single name: `make test` compares `glob_match` with the C library's `fnmatch` on 30000 random patterns, including broken ones.
- **`*` and `?` also match `/` and a leading `.`**: test a file *name* (from [[path_base]] or [[dir_next]]), not a whole path, if that matters. (`ls *` hides dot files because the shell adds that rule, not the pattern.)
- **Details of sets:** a `]` right after `[` or `[!` is a member (`[]a]`); a `-` first or last is a member (`[a-]`); a range written backwards (`[z-a]`) matches nothing; a `[` without a closing `]` is an ordinary character. A `\` at the very end of the pattern never matches.
- **Bytes, not characters:** `?` matches one byte, so it does not match a whole `é` (two bytes in UTF-8); `*` is fine with any UTF-8 text. Case matters (`*.ASM` does not match `main.asm`).
- Character classes such as `[[:digit:]]` are not supported: write `[0-9]`.
- Fast: no memory, no recursion. A mismatch makes the last `*` take one more byte and retries from there, so even `*a*a*a*b` against a long string is quick.

## Under the hood
```nasm
    push PATTERN
    push S
    pop rsi
    pop rdi
    call nk_glob_match
```
[[nk_glob_match]] walks both strings once, remembering only the position after the last `*` and where its match ended; sets are parsed in place each time they are reached.

## See also
- [[path_base]], [[path_ext]], [[dir_walk]]
- [[Application - ff]]: `-name` is `glob_match`
- [[str_eq]], [[str_ends]]
- [[dir.inc]]
