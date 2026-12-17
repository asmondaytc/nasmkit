---
tags: [recipe]
---
# Recipe - Count Words with a Map

**Goal:** read text from standard input, count how often each word occurs (ignoring case and punctuation), and print the most frequent words, most frequent first. The assembly version of `tr | sort | uniq -c | sort -rn | head`.

Ingredients: the buffered line reader ([[read_line]]), [[next_token]] to split lines, a [[map.inc|map]] for the counts ([[map_slotn]] + `inc qword [rax]`), a [[vec.inc|vector]] of results sorted with [[vec_sort]], [[print]] for the table, and [[proc]] to keep it readable.

## The program

The input file `story.txt`:

```text
The quick brown fox jumps over the lazy dog. The dog sleeps;
the fox runs. A quick fox, a lazy dog: "the end" (of the story).
```

```nasm
; wordcount.asm - count the words on stdin, print the most frequent
;   usage: wordcount [N] < text      (N = how many to show, default 10)
%include "proc.inc"
%include "file.inc"
%include "str.inc"
%include "fmt.inc"
%include "map.inc"
%include "vec.inc"

struc Entry                         ; one result row: 16 bytes
  .key:   resq 1                    ; the map's own copy of the word
  .count: resq 1
endstruc

section .bss
rd:      resb NkReader_size         ; buffered stdin reader
line:    resb 65536 + 1             ; the current line, NUL-terminated
cursor:  resq 1
counts:  resb Map_size              ; word -> count
rows:    resb Vec_size              ; Entry items, for sorting
iter:    resq 1

section .text
global _start

; read every line, split it into lower-case words, count them
proc count_words
    uses rbx, r12
    reader_init rd, STDIN
.line:
    read_line rd                    ; rax = line, rdx = length (no newline)
    test rax, rax
    jz .eof                         ; 0 = end of input
    mov rbx, rax
    mov r12, rdx
    mem_copy line, rbx, r12         ; copy the line (it is not NUL-terminated)
    mov byte [line + r12], 0        ; ...and terminate the copy
    str_lower line
    lea rax, [line]
    mov [cursor], rax
.word:
    next_token cursor, ` \t.,;:!?"()[]-`
    test rax, rax
    jz .line
    map_slotn counts, rax, rdx      ; the word, as pointer + length
    inc qword [rax]
    jmp .word
.eof:
endproc

; by_count(a, b) - the order of the rows: count down, then A-Z
;   a and b are ADDRESSES of two Entry items
proc by_count, a, b
    mov rax, [a]
    mov rcx, [b]
    mov rdx, [rcx + Entry.count]
    .if rdx != [rax + Entry.count]
        sub rdx, [rax + Entry.count]    ; the bigger count first
        return rdx
    .endif
    str_cmp qword [rax + Entry.key], qword [rcx + Entry.key]
endproc

; copy the map into a vector of Entry and sort it
proc sort_rows
    uses rbx, r12
    vec_init rows, Entry_size
    mov qword [iter], 0
.collect:
    map_next counts, iter           ; rax = key, rdx = value, 0 at the end
    test rax, rax
    jz .sort
    mov rbx, rax
    mov r12, rdx
    vec_add rows
    mov [rax + Entry.key], rbx
    mov [rax + Entry.count], r12
    jmp .collect
.sort:
    vec_sort rows, by_count
endproc

proc run, argc, argv
    uses rbx, r12
    mov r12, 10                     ; how many to show
    .if qword [argc] > 1
        mov rax, [argv]
        parse_udec qword [rax + 8]
        mov r12, rax
    .endif
    map_init counts
    invoke count_words
    invoke sort_rows
    print "%d different words\n", qword [counts + Map.count]
    xor ebx, ebx
    .while rbx u< r12 && rbx u< [rows + Vec.len]
        vec_at rows, rbx
        print "%7d  %s\n", qword [rax + Entry.count], qword [rax + Entry.key]
        inc rbx
    .endw
    vec_free rows
    map_free counts
    return 0
endproc

_start:
    mov rdi, [rsp]
    lea rsi, [rsp + 8]
    invoke run, rdi, rsi
    quit rax
```
```text
$ ./build/wordcount 5 < story.txt
14 different words
      6  the
      3  dog
      3  fox
      2  a
      2  lazy
```

The same result from the shell, to compare:

```text
$ tr 'A-Z' 'a-z' < story.txt | tr -s ' \t.,;:!?"()[]\-' '\n' | grep -v '^$' | sort | uniq -c | sort -k1,1nr -k2,2 | head -5
      6 the
      3 dog
      3 fox
      2 a
      2 lazy
```

## How it works

1. **Reading lines.** [[reader_init]] sets up a 64 KiB buffered reader on stdin; each [[read_line]] returns the next line as pointer + length (`rax` = 0 at the end of input). The line is not NUL-terminated and lives in the reader's buffer only until the next call.
2. **A NUL-terminated copy.** [[mem_copy]] copies exactly `length` bytes into `line` and a `0` byte is stored after them, so [[str_lower]] can change the text and [[next_token]] can walk it. ([[str_copy]] is not the right tool for a pointer + length piece: it measures the whole source with `strlen` for its result, which would read past the end of an unterminated line.)
3. **Splitting.** `next_token cursor, ...` skips delimiter characters and returns the next word as pointer + length. The delimiters are a backquoted string literal: a backquoted literal can contain `\t` and `"`, and any string literal given to a macro becomes a pointer to that text ([[How Macro Arguments Are Passed#String literals]]).
4. **Counting.** `map_slotn counts, rax, rdx` returns the address of the word's counter, creating it with 0 the first time; `inc qword [rax]` counts. The map copies each new word, so the line buffer can be reused for the next line.
5. **Sorting.** [[map_next]] walks the map in arbitrary order. Each entry (pointer to the map's copy of the word, and the count) goes into a vector of 16-byte `Entry` items with [[vec_add]]. [[vec_sort]] orders them with the comparison `by_count`: a [[proc]] that gets the *addresses* of two items and returns a negative, zero or positive `rax`. Here: the bigger count first (`b.count - a.count`), and alphabetically ([[str_cmp]]) among equal counts. `vec_sort` is stable and about as fast as C's `qsort`, so a million different words are no problem.
6. **Output.** `print "%7d  %s\n"` prints the first N rows; N comes from the first argument via [[parse_udec]] (default 10).

The program uses only system calls: no libc. Memory for the map, the keys and the vector comes from [[heap.inc]]; everything is released before exit with [[vec_free]] and [[map_free]] (not strictly needed just before exit, but a good habit in a function that may be reused).

## Variations

- **Case-sensitive counts:** remove `str_lower line`.
- **Count lines instead of words:** `map_slotn counts, rbx, rdx` right after [[read_line]] (with `rbx` = line), no tokenising.
- **Unique words only, in order of first appearance:** use the `rdx` result of [[map_slotn]]: it is 1 the first time a word is seen; print the word then.
- **Ignore short words:** `.continue rdx u< 3` style checks on the token length before counting (inside a [[while]] loop), or a `cmp rdx, 3` / `jb` with plain labels as in the program.

## See also
- [[map.inc]], [[vec.inc]], [[vec_sort]], [[file.inc]], [[str.inc]], [[fmt.inc]]
- [[Example - wc]]: counting lines, words and bytes
