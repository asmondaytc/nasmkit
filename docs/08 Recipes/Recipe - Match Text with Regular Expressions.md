---
tags: [recipe, layer/regex]
---
# Recipe - Match Text with Regular Expressions

**Goal:** find text by its shape (a number, a date, a word at a word boundary, a "key = value" line) with [[regex.inc]], from a quick format check up to a `grep` for big files.

## The steps
1. **Compile the pattern once** with [[regex_compile]], before any loop. Write it in "double quotes" (NASM's backquote strings would turn `\d` and `\b` into other bytes). If it comes from the user, check for 0 and show the message with its offset: `rdx` is the message, `rcx` the offset.
2. **Pick the search that fits the question:**

| Question | Macro |
|---|---|
| Does this whole string have the format? (input checks) | [[regex_match]] `H, CSTR` |
| Where is the first match? | [[regex_search]] `H, BUF, LEN` |
| Where are all the matches? | [[regex_search_from]] in a loop, from the end of the last match (one further after an empty one) |
| What are the parts of the match? | [[regex_exec]] with a `CAPS` array of `2 * (groups + 1)` qwords ([[regex_groups]]) |
| Which lines match? (a `grep`) | [[regex_find_line]], again from after each line found |

3. **Keep handles and positions in `rbx`, `r12`-`r15` or memory:** the macros clobber the other registers.
4. [[regex_free]] the handle when done.

## A grep with line numbers and colors
`grepre [-i] PATTERN FILE` prints each matching line with its number and every match in red. [[regex_find_line]] finds the lines (it jumps from one candidate to the next with [[mem_find]] and tests each with a DFA, so most of the file is never looked at by the matcher); [[mem_count]] counts the newlines skipped over for the line numbers; only on the lines found, [[regex_search_from]] finds the matches to color.

```nasm
; grepre.asm - print the lines of a file that match a regular expression,
; with line numbers and the match in red:  grepre [-i] PATTERN FILE
%include "regex.inc"
%include "fmt.inc"
%include "args.inc"
%include "file.inc"

section .bss
re:      resq 1
lineno:  resq 1         ; number of the line at [done]
done:    resq 1         ; where the lines not yet counted start

section .text
global _start
_start:
    args_init
    xor ebx, ebx                        ; flags
    mov r12d, 1                         ; first argument after the options
    arg 1
    test rax, rax
    jz usage
    str_eq rax, "-i"
    .if rax == 1
        mov ebx, REGEX_ICASE
        inc r12
    .endif
    lea rax, [r12 + 1]
    arg rax
    test rax, rax
    jz usage
    mov r13, rax                        ; FILE
    arg r12                             ; PATTERN
    mov r14, rax
    regex_compile r14, rbx
    .if rax == 0
        mov r15, rcx                    ; (eprint clobbers rcx)
        eprint "grepre: %s at %d in the pattern\n", rdx, r15
        sys_exit 2
    .endif
    mov [re], rax
    read_file r13
    jerr no_file
    mov r12, rax                        ; the rest of the text
    mov r13, rdx                        ; its length
    mov [done], rax
    mov qword [lineno], 1
    xor r15d, r15d                      ; matching lines
.next:
    regex_find_line qword [re], r12, r13
    test rax, rax
    jz .end
    lea r14, [r12 + rdx]                ; the line ...
    mov rbx, rcx
    sub rbx, rdx                        ; ... and its length
    push rcx
    push rcx
    mov rax, r14                        ; count the lines before it
    sub rax, [done]
    mem_count qword [done], rax, 10
    add [lineno], rax
    mov [done], r14
    call show_line
    inc r15
    pop rcx
    pop rcx
    inc rcx                             ; on after the line's '\n'
    add r12, rcx
    sub r13, rcx
    jg .next
.end:
    .if r15 == 0
        sys_exit 1                      ; like grep: 1 = nothing found
    .endif
    sys_exit 0

; show_line: "NUMBER:" and line r14 (length rbx), each match in red
show_line:
    push r12
    push r13
    print "%d:", qword [lineno]
    xor r12d, r12d                      ; printed up to here
    xor r13d, r13d                      ; search from here
.match:
    regex_search_from qword [re], r14, rbx, r13
    test rax, rax
    jz .rest
    .if rcx == rdx                      ; an empty match: nothing to color
        lea r13, [rcx + 1]
        cmp r13, rbx
        jbe .match
        jmp .rest
    .endif
    push rcx
    push rdx
    lea rsi, [r14 + r12]                ; before the match
    sub rdx, r12
    print "%S", rsi, rdx
    pop rdx
    pop rcx
    mov r12, rcx
    mov r13, rcx
    lea rsi, [r14 + rdx]                ; the match
    sub rcx, rdx
    print "\e[1;31m%S\e[0m", rsi, rcx
    jmp .match
.rest:
    lea rsi, [r14 + r12]
    mov rdx, rbx
    sub rdx, r12
    print "%S\n", rsi, rdx
    pop r13
    pop r12
    ret

no_file:                                ; rax = -errno, r13 = FILE
    errno_str rax
    eprint "grepre: %s: %s\n", r13, rax
    sys_exit 2

usage:
    eprint "usage: grepre [-i] PATTERN FILE\n"
    sys_exit 2
```
The file `log.txt`:
```text
Error: disk full
all good
warning: low memory (90%)

ERROR 42 in line 7
error-free run
```
The color codes are shown by `cat -v` as `^[[1;31m` (red) and `^[[0m` (normal); in a terminal the matches are simply red:
```text
$ ./grepre -i '\berror\b' log.txt | cat -v
1:^[[1;31mError^[[0m: disk full
5:^[[1;31mERROR^[[0m 42 in line 7
6:^[[1;31merror^[[0m-free run
$ ./grepre 'o+' log.txt | cat -v
1:Err^[[1;31mo^[[0mr: disk full
2:all g^[[1;31moo^[[0md
3:warning: l^[[1;31mo^[[0mw mem^[[1;31mo^[[0mry (90%)
6:err^[[1;31mo^[[0mr-free run
$ ./grepre -i '^\w+ \d+|\(\d+%\)' log.txt | cat -v
3:warning: low memory ^[[1;31m(90%)^[[0m
5:^[[1;31mERROR 42^[[0m in line 7
$ ./grepre 'disk (full' log.txt; echo "exit status $?"
grepre: missing ) at 5 in the pattern
exit status 2
$ ./grepre 'zzz' log.txt; echo "exit status $?"
exit status 1
$ ./grepre 'x' nofile; echo "exit status $?"
grepre: nofile: No such file or directory
exit status 2
```
The exit status is 0 if a line matched, 1 if none did, 2 for a bad pattern or file, as with `grep`, so `grepre 'x' f && ...` works in scripts. That is why a file that cannot be read does not go through [[or_die]] (which exits with 1): [[errno_str]] gives the text of the error for a message of the program's own.

## Searching on all cores
A compiled regex is read-only: compile it once in the main thread and let every thread search with the same handle, for example one file per piece of work with [[parallel_for]] or a work queue (see [[Recipe - Use All CPU Cores]]). Each search keeps its working memory on its own stack. Only [[regex_free]] must wait until all threads are done.

## Making it fast
- Line searches: use [[regex_find_line]] rather than [[regex_search]] on the whole file. It needs only a yes or no per line, which lets it use the DFA.
- A pattern with a piece of plain text in it (`\bnk_\w+\(`: `nk_`; `^\s*#define`: `#define`) is found at [[mem_find]] speed: lines without that text are skipped without running the matcher. [[regex_literal]] shows which text a pattern has.
- Patterns are compiled in microseconds, but not in a loop over lines: compile before.
- Every pattern runs in time proportional to the text: no pattern can make a search hang, also not one typed by a user.

## Pitfalls
- `$` is the end of the text or the place before a final `\n`, as in Python (`\Z`: only the very end); [[regex_find_line]] makes it the end of each line.
- After an empty match (`a*`, `\b`), search on one byte further, or the loop never ends.
- `.` and `[^x]` match one byte: a UTF-8 letter outside ASCII is two to four bytes.
- `\b` inside `[ ]` is a backspace, as in Python.

## See also
- [[regex.inc]] (the syntax table, how a match is chosen, Python's rules for `$` and for loops around empty matches)
- [[Recipe - Read a File Line by Line]], [[mem_find]], [[glob_match]], [[errno_str]]
- [[Application - seek]]: the same on all cores, for whole trees
