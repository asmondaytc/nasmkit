---
tags: [layer]
---
# regex.inc

Regular expressions without libc, in the syntax of `grep -E` and Python's `re`: find a pattern in a buffer, get the text of its `( )` groups, check that a whole string has a format, or find the lines of a file that match, as `grep` does. The matcher never backtracks, so its time grows in step with the text: a pattern like `(a*)*b`, which makes Perl, Python or PCRE run for years on 50 KB of `a`s, takes a few milliseconds here.

```nasm
%include "regex.inc"
    regex_compile "(\d+)-(\d+)", 0      ; rax = handle (0: bad pattern,
    mov rbx, rax                        ;  rdx = message, rcx = offset)
    regex_search rbx, buf, len          ; rax = 1/0, rdx = start, rcx = end
    regex_exec rbx, buf, len, 0, caps   ; the same + every group in caps
    regex_match rbx, cstr               ; rax = 1 if the WHOLE string matches
    regex_find_line rbx, buf, len       ; the first matching line (like grep)
    regex_free rbx
```

## When to use it
When the text you look for has a shape rather than a fixed spelling: dates, numbers, names, "key = value" lines, log lines with a level, words at word boundaries. For one fixed string, [[mem_find]] and [[str_find]] are simpler and faster (and [[regex_find_line]] notices by itself that a pattern is only text, and uses [[mem_find]]).

## What it includes and needs
- Includes [[str.inc]] (so [[mem_find]], [[mem_count]], [[strlen]], [[or_die]], `.if` ... come along). The examples also include [[fmt.inc]] for [[print]].
- Runtime: `lib/regex.asm` in `libnasmkit.a`, which uses the heap ([[heap.inc]]) and the memory searches of `lib/memfind.asm`. No libc.

## Macros
| Macro | Does | Result |
|---|---|---|
| [[regex_compile]] `PATTERN, FLAGS` | compile a pattern (a NUL-terminated string) | `rax` = handle, or 0: `rdx` = message, `rcx` = offset |
| [[regex_free]] `H` | give its memory back | — |
| [[regex_search]] `H, BUF, LEN` | the first match in `LEN` bytes | `rax` = 1 / 0, `rdx` = start, `rcx` = end |
| [[regex_search_from]] `H, BUF, LEN, FROM` | the same, from offset `FROM` on | the same |
| [[regex_exec]] `H, BUF, LEN, FROM, CAPS` | the same, and the start and end of every group | the same, `CAPS` filled |
| [[regex_match]] `H, CSTR` | does the whole string match? | `rax` = 1 / 0 |
| [[regex_groups]] `H` | number of `( )` groups | `rax` |
| [[regex_find_line]] `H, BUF, LEN` | the first line that matches | `rax` = 1 / 0, `rdx` = line start, `rcx` = line end |
| [[regex_literal]] `H` | the text every match must contain | `rax` = address or 0, `rdx` = length, `rcx` = 1 if exact |

Flags (add them): `REGEX_ICASE` (ASCII letters in either case), `REGEX_MULTILINE` (`^` and `$` also at line starts and ends). Constants: `REGEX_MAX_REPEAT` (1000), `REGEX_MAX_INST` (65536, the biggest compiled program).

All offsets are byte offsets from `BUF`; a match is the bytes from start up to (not including) end, so its length is `rcx - rdx`.

## Syntax
| Pattern | Matches |
|---|---|
| `abc` | those bytes |
| `.` | any byte except `\n` |
| `[abc]` `[a-z]` `[^0-9]` | one byte of the set; `^` first: not in the set; `]` first or `-` first/last are plain bytes; escapes work inside (`[\t\]\\\-]`, `[\d_]`); `\b` inside is backspace |
| `\d` `\w` `\s` | digit `[0-9]`, word byte `[A-Za-z0-9_]`, space `[ \t\n\r\f\v]` |
| `\D` `\W` `\S` | the opposite |
| `^` | the start of the text (with `REGEX_MULTILINE` also after each `\n`) |
| `$` | the end of the text, or just before a final `\n` (as in Python); with `REGEX_MULTILINE` also before each `\n` |
| `\A` `\Z` | the start / the very end of the text, always |
| `\b` `\B` | a word boundary (a word byte on one side only) / not one |
| `x*` `x+` `x?` | 0 or more, 1 or more, 0 or 1 of `x` (as many as possible) |
| `x{n}` `x{n,}` `x{,m}` `x{n,m}` | exactly n, at least n, at most m, n to m (counts up to 1000) |
| `x*?` `x+?` `x??` `x{n,m}?` | lazy: as few as possible |
| `(x)` | a group: its match is reported by [[regex_exec]] (numbered by its `(` from 1) |
| `(?:x)` | a group that only groups (not counted) |
| `x\|y` | `x` or `y` (`x` preferred) |
| `\t \n \r \f \v` | tab, newline, carriage return, form feed, vertical tab |
| `\xHH` | the byte with hex value HH (exactly two digits) |
| `\.` `\*` `\\` ... | a backslash before any punctuation: that byte itself |
| `{` | a plain `{` when it does not start a valid count (`a{`, `a{x}`, as in Python) |

**Bytes, not Unicode:** a "character" is one byte. A UTF-8 letter like `é` in a pattern is two bytes and matches those two bytes, so plain text in any language works; but `.` matches one byte of it, `[é]` is a set of its two bytes, `\w` and `REGEX_ICASE` know only ASCII letters.

**Not supported** (compile error, never a wrong match): backreferences `\1`, lookahead and lookbehind `(?=` `(?!` `(?<=`, inline flags `(?i)`, named groups `(?P<n>`, atomic groups and possessive quantifiers (`a*+` is "multiple repeat"), POSIX classes `[[:alpha:]]`, Unicode classes, octal escapes, `\u`.

## How a match is chosen
**Leftmost-first**, as in Python, Perl, JavaScript and Rust: of all matches, those starting at the leftmost position win; among them the one the pattern prefers: earlier alternatives before later ones, greedy loops taking as much as they can, lazy ones as little. So `a|ab` on `ab` matches `a` (POSIX `grep` would take the longer `ab`; for whole lines, as in [[regex_find_line]], the two rules always agree). A group inside a loop reports its last iteration; a group that took no part reports -1, -1.

The tests check this against Python's `re` on bytes patterns with tens of thousands of random patterns (spans, all groups, whole-string matches, matching lines), loops around empty matches and texts ending in `\n` included. Two places where a backtracking matcher has rules of its own, and regex.inc follows them:
- **`$`** (without `REGEX_MULTILINE`) matches at the end of the text and also just before a `\n` that is the last byte: `c$` finds the `c` in `abc\n` (bytes 2 to 3). `\Z` is only the very end. In [[regex_find_line]] a line never contains its `\n`, so `$` is the end of the line, as in `grep`.
- **Python's rule for loops around something that can match the empty string**, like `(a?)*`, `(|a)+`, `(a*)*`, `(?:\b|a){2,5}`: an iteration of the loop that took no byte is accepted, but it is the last one: the loop does not go around again from there, the rest of the pattern follows. Only the optional iterations count: for `x{2,5}` the first 2 always run, and the first optional one is always tried. The groups are those of the iterations of the path taken, so a group reports the empty last iteration:

| Pattern, text | match | group 1 | why |
|---|---|---|---|
| `(\|a)*` on `aa` | 0-0 | 0-0 | the first iteration takes the empty alternative: the loop ends there |
| `(a?)*` on `aa` | 0-2 | 2-2 | two iterations take an `a`, a third takes nothing and ends the loop |
| `(a*)*` on `b` | 0-0 | 0-0 | one empty iteration |
| `(\|a)*?b` on `aab` | 0-3 | 1-2 | lazy: an empty iteration with no `b` after it fails, the `a` is taken |
| `(a\|())+?$` on `aa` | 0-2 | 1-2 | group 2 is -1, -1: the path that set it failed |

(How: the compiler writes such a loop's body twice, once for an iteration that has not taken a byte yet and whose end leaves the loop, and once for after its first byte. The program stays an automaton without counters, so the VM and the DFA run it unchanged and the time stays linear. The cost: for each such loop nested in another one the body doubles, so `((a?){0,100}){0,100}` is "pattern too big", Python takes it.)

What is left different from Python: counts above 1000 are an error, and the big nested counts above; everything else that Python has and regex.inc does not is a compile error (see "Not supported"), never a different match.

## How it works
1. [[regex_compile]] parses the pattern and compiles it to a small program for a **Pike VM** (Rob Pike's design, described by Russ Cox in "Regular Expression Matching: the Virtual Machine Approach"): instructions to test a byte or a byte set, to split into two threads, to jump, to save a position, to check `^ $ \b`, and to report a match. `x{2,4}` is written out as `x x (x (x)?)?`.
2. A search runs **all threads at once**, one text byte after the other. A thread that reaches an instruction another thread already holds at this position is dropped, so there are never more threads than instructions: the time is at most text length times program size, never exponential. Threads are kept in priority order and a match cuts the ones behind it, which gives the leftmost-first answer and the groups.
3. Before any of that, the **longest plain text that every match must contain** (`define` for `^\s*#\s*define\s+(\w+)`, see [[regex_literal]]) is looked for with the SIMD [[mem_find]]: no copy of it, no match, without running the VM at all. While no thread is alive, the VM jumps ahead to the next byte a match can start with ([[mem_chr]] when there is only one).
4. [[regex_find_line]] answers only "does this line match?", so it can use a **lazy DFA**: each set of threads becomes one state, and each state learns, the first time it meets a byte, which state comes next. After a few lines all needed states exist and a line costs one table step per byte. It jumps to candidate lines with [[mem_find]] when the pattern has a required text; a pattern that is only text runs no matcher at all.

Speed, as one measurement on a 3.5 MB text of the kit's sources (Ryzen 5 5600X): counting the lines matching `(a|b|c|d)(e|f)[xyz]{2}` took 5 ms with the DFA, 31 ms with the VM alone; with a required text (`\bnk_[a-z_]+\(`) under 1 ms. The VM alone runs at roughly 10 to 500 MB/s depending on how many threads the pattern keeps alive.

## Threads and memory
- A compiled regex is never written to by a search: **any number of threads can search with the same handle at the same time**. Each call has its own work area: on the stack up to 32 KiB, from the heap above that (patterns of more than about 400 instructions). [[regex_find_line]] also keeps its DFA on the stack: up to about 90 KiB (programs up to 512 instructions; bigger ones use the VM). Thread stacks from [[thread_start]] are 1 MiB, enough.
- The handle is one heap block: [[regex_free]] it when done. The searches return `rax = -ENOMEM` only if a very big pattern finds no heap memory for its work area.

## A complete program
Every e-mail address in a text, with its user and domain as groups. [[regex_exec]] goes on from the end of the last match:

```nasm
; emails.asm - list the e-mail addresses in a text, with user and domain
%include "regex.inc"
%include "fmt.inc"

section .data
text: db "Write to ted@example.org or to SALES@Shop.example.COM;", 10
      db "not to @nobody, user@ or a.b@c (no dot after the @).", 10
text_len equ $ - text

section .bss
caps: resq 2 * 3                        ; the match, user, domain

section .text
global _start
_start:
    regex_compile "\b([\w.+-]+)@([a-z0-9-]+(?:\.[a-z0-9-]+)+)\b", REGEX_ICASE
    mov rbx, rax
    xor r12d, r12d                      ; search from here
.next:
    regex_exec rbx, text, text_len, r12, caps
    test rax, rax
    jz .done
    mov r12, rcx                        ; next time: after this match
    mov rsi, [caps + 16]                ; user: group 1
    mov rcx, [caps + 24]
    sub rcx, rsi
    add rsi, text
    mov rdi, [caps + 32]                ; domain: group 2
    mov r8, [caps + 40]
    sub r8, rdi
    add rdi, text
    print "user %-6S domain %S\n", rsi, rcx, rdi, r8
    jmp .next
.done:
    regex_free rbx
    sys_exit 0
```
```text
user ted    domain example.org
user SALES  domain Shop.example.COM
```
A `grep` with line numbers and colored matches is in [[Recipe - Match Text with Regular Expressions]].

## Pitfalls
- **Write patterns in "double quotes".** NASM's backquote strings turn `\d`, `\b`, `\n` into other bytes before the regex sees them (`` `\b` `` is a backspace!). In `"..."` and `'...'` a backslash stays a backslash.
- **`$` also matches before a final `\n`** (as in Python): `^\d+$` finds `42` in `42\n` (a check of input read with its newline passes), and a match of `x$` in `x\n` ends before the `\n`. To accept only the very end, write `\Z`.
- **[[regex_find_line]] matches each line alone:** `^` and `$` are the line's ends (with or without `REGEX_MULTILINE`) and a pattern containing `\n` never matches.
- **Empty matches** (`a*`, `^`, `\b`): when you search again after one, start one byte further, or the same empty match comes back forever (see [[regex_search_from]]).
- **[[regex_exec]] needs room** for 2 qwords per group plus 2 for the whole match ([[regex_groups]]); on "no match" `CAPS` keeps its old contents.
- The macros clobber `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`-`r11`; the searches also `xmm0`-`xmm7` ([[mem_find]] and [[mem_chr]] are used inside; [[regex_match]] only `xmm0`, `xmm1`). Keep handles and positions in `rbx`, `r12`-`r15` or memory.

## See also
- [[Recipe - Match Text with Regular Expressions]]
- [[mem_find]], [[mem_find_nocase]], [[str_find]], [[glob_match]] (shell patterns like `*.asm`)
- [[Application - seek]]: `seek -E` finds lines with [[regex_find_line]] and the matches in a line (for colors and `-w`) with [[regex_search_from]]
- [[libnasmkit Routines#lib/regex.asm]]
