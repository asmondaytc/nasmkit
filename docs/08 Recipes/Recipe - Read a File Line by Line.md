---
tags: [recipe, layer/file]
---
# Recipe - Read a File Line by Line

**Goal:** process a text file one line at a time: number lines, search them, count them, find the longest.

nasmkit has two ways to do it, both in [[file.inc]]:

| | Buffered reader: [[reader_init]] + [[read_line]] | Whole file: [[read_file]] + [[next_line]] |
|---|---|---|
| Input | any file descriptor: files, stdin, pipes, sockets | a path (regular files, `/proc` files) |
| Memory | a fixed 64 KiB buffer, any input size | the whole file in memory |
| Line lifetime | until the next `read_line` | until [[free_file]] |
| Use it when | the input may be large or a pipe | you need several lines at once, or random access |

## Method 1: the buffered reader

This program prints each line of a file, or of stdin, with its number.

```nasm
; numlines.asm - print each line of FILE (or stdin) with its line number
;   numlines [FILE]
%include "io.inc"
%include "file.inc"

section .bss
rd:     resb NkReader_size      ; the reader: fd, positions, 64 KiB buffer

section .text
global _start
_start:
    mov edi, STDIN              ; default input: stdin
    cmp qword [rsp], 2          ; argc >= 2 ?
    jb .have_fd
    mov rbx, [rsp + 16]         ; argv[1]
    sys_open rbx, O_RDONLY
    or_die "numlines: open"
    mov rdi, rax
.have_fd:
    reader_init rd, rdi

    xor r12d, r12d              ; r12 = line number
.line:
    read_line rd                ; rax = line, rdx = length, rcx = 1 if newline
    test rax, rax
    jz .eof                     ; 0: end of input
    js .error                   ; negative: -errno
    mov r13, rax                ; keep the line: the macros below clobber rax..r11
    mov r14, rdx
    inc r12
    print_udec r12
    print_lit ": "
    sys_write STDOUT, r13, r14
    print_nl
    jmp .line

.error:
    die "numlines: read"
.eof:
    sys_exit 0
```

```sh
tools/nkbuild numlines.asm
```
```text
$ printf 'first line\nsecond, longer line\n\nlast line has no newline' > sample.txt
$ build/numlines sample.txt
1: first line
2: second, longer line
3: 
4: last line has no newline
$ printf 'alpha\nbeta\n' | build/numlines
1: alpha
2: beta
$ build/numlines nope; echo "exit=$?"
numlines: open: No such file or directory (errno 2)
exit=1
```

### Step by step

1. **Reserve the reader.** `rd: resb NkReader_size` in `.bss`. `NkReader` is a structure defined in `file.inc`: a file descriptor, positions, an end-of-file flag and a 64 KiB buffer.
2. **Pick the descriptor.** stdin is descriptor 0 (`STDIN`). For a file, [[sys_open]] it with `O_RDONLY` and check with [[or_die]]. `argv[1]` is at `[rsp + 16]` in a `_start` program ([[Recipe - Process Command-Line Arguments]]).
3. **Initialise** with [[reader_init]] `READER, FD`. It only stores the descriptor and resets the counters; nothing is read yet.
4. **Loop on [[read_line]].** Each call returns:
   - `rax` = address of the line (inside the reader's buffer), `rdx` = its length *without* the newline, `rcx` = 1 if a newline ended it, 0 if it is a final line without one;
   - `rax` = 0 at end of input;
   - `rax` = `-errno` on a read error, so `js` catches it.
5. **Save the line before calling other macros.** [[print_udec]], [[print_lit]] and the `sys_*` macros clobber `rax`, `rcx`, `rdx` ([[Clobbered Registers]]), so the program copies the line address and length into `r13` and `r14` first.
6. **Print the line** with [[sys_write]] `STDOUT, r13, r14`: a line is not NUL-terminated, so it is written by length ([[Strings - Length vs NUL-terminated]]).
7. **On error**, [[die]] prints `numlines: read: <message> (errno N)` and exits; it expects `-errno` in `rax`, which `read_line` left there.

The line is only valid until the next `read_line`: the reader reuses its buffer. Copy it if you need to keep it.

A line longer than 64 KiB comes back in 64 KiB pieces, each with `rcx` = 0 except the last.

## Method 2: the whole file in memory

This program finds the longest line of a file. It must remember a line while reading the next ones, which is easy when the whole file stays in memory.

```nasm
; longest.asm - find the longest line of a file, using read_file + next_line
;   longest FILE
%include "io.inc"
%include "file.inc"

section .bss
cursor:   resq 1                ; next_line keeps its position here
best_len: resq 1
best_ptr: resq 1
best_no:  resq 1

section .text
global _start
_start:
    cmp qword [rsp], 2
    jb .usage
    mov rbx, [rsp + 16]         ; argv[1]
    read_file rbx               ; rax = whole file, NUL-terminated; rdx = size
    or_die "longest"
    mov r15, rax                ; keep the buffer to free it later
    mov [cursor], rax

    xor r12d, r12d              ; r12 = line number
.line:
    next_line cursor            ; rax = line or 0, rdx = length
    test rax, rax
    jz .done
    inc r12
    cmp rdx, [best_len]
    jbe .line                   ; not longer: keep the earlier one
    mov [best_len], rdx
    mov [best_ptr], rax
    mov [best_no], r12
    jmp .line

.done:
    print_lit "line "
    print_udec qword [best_no]
    print_lit " ("
    print_udec qword [best_len]
    print_lit " bytes): "
    sys_write STDOUT, qword [best_ptr], qword [best_len]
    print_nl
    free_file r15               ; best_ptr points into it: free after use
    sys_exit 0

.usage:
    fail "usage: longest FILE"
```
```text
$ build/longest sample.txt
line 4 (24 bytes): last line has no newline
$ build/longest; echo "exit=$?"
usage: longest FILE
exit=1
```

### Step by step

1. [[read_file]] `PATH` reads the whole file into a new private, writable buffer and returns it in `rax`, with the size in `rdx`. On failure `rax` is `-errno`, checked by [[or_die]]. The buffer ends with a 0 byte, which [[next_line]] uses to find the end.
2. Keep the buffer address (`r15`) to free it later.
3. `cursor` is a qword in memory holding the current position. Set it to the start of the buffer.
4. [[next_line]] `cursor` returns the next line (`rax` = start, `rdx` = length without the newline, `rcx` = 1 if it had one) and advances `cursor`. At the end, `rax` = 0. It never fails.
5. Lines point into the buffer, so `best_ptr` stays valid until [[free_file]]. Free the buffer only after the last use.

`read_file` also works for files whose size reads as 0, such as `/proc/self/status`: it grows the buffer as it reads.

## Method 3: shorter with print and %S

[[next_line]] and [[read_line]] return each line as an address and a length. [[print]]'s `%S` conversion prints exactly such a pair, so a numbered listing needs one line of output code:

```nasm
; numbered.asm - print a file with line numbers, using print and %S
%include "file.inc"
%include "fmt.inc"
%include "io.inc"

section .bss
cursor: resq 1

section .text
global _start
_start:
    cmp qword [rsp], 2
    jb .usage
    mov rbx, [rsp + 16]         ; argv[1]
    read_file rbx
    or_die "read_file"
    mov [cursor], rax
    xor r12d, r12d              ; line number
.line:
    next_line cursor            ; rax = line, rdx = length (0 at the end)
    test rax, rax
    jz .done
    inc r12
    print "%4d | %S\n", r12, rax, rdx
    jmp .line
.done:
    sys_exit 0
.usage:
    eprint "usage: numbered FILE\n"
    sys_exit 2
```

With the `sample.txt` from Method 1, run as `./build/numbered sample.txt`:

```text
   1 | first line
   2 | second, longer line
   3 | 
   4 | last line has no newline
```

`%4d` pads the line number to four columns. To work on the words of a line, split it with [[next_token]]; to drop surrounding blanks, make a NUL-terminated copy and use [[str_trim]]. For a line from [[read_line]] copy it with [[mem_copy]] and store the `0` after it yourself: [[str_copy]] would measure the unterminated source with `strlen` and read past the line.

## Variations

- **Only count lines:** keep a counter and add `rcx` for every line (not 1): that is how `wc -l` counts, and a final line without a newline does not count. [[Example - wc]] does this.
- **Search for text:** [[mem_find]] `LINE, LEN, TEXT, TEXTLEN` finds a fixed text in a line (SIMD; [[mem_find_nocase]] ignores the case of ASCII letters); [[str_starts]] tests a prefix of a NUL-terminated copy. For patterns, [[regex_find_line]] goes through the whole buffer from `read_file` and stops only at matching lines ([[Recipe - Match Text with Regular Expressions]]).
- **Modify lines in place:** the `read_file` buffer is writable. Upper-case it, then write it back with [[write_file]] `PATH, BUF, LEN`.
- **Split a line into fields:** [[mem_chr]] `LINE, LEN, ','` finds the next separator; [[next_token]] splits a NUL-terminated copy at any of several characters ([[Recipe - Count Words with a Map]]). [[mem_count]] `BUF, LEN, 10` counts the newlines of a whole buffer at once.
- **Lines from a socket:** `reader_init rd, r13` with a connected socket descriptor works the same way.
- **Several readers at once:** each needs its own `NkReader` (64 KiB) in `.bss`, or a block from [[mem_alloc]] `NkReader_size`.

## See also
- [[print]] (`%S`), [[next_token]], [[str_trim]], [[mem_find]], [[mem_chr]]
- [[Recipe - Match Text with Regular Expressions]], [[Recipe - Build Output in a Buffer]]
- [[file.inc]], [[nk_read_line]], [[nk_next_line]]
- [[Example - wc]], [[Example - cat]]
- [[Error Handling]]
- [[Recipe - Allocate Memory]]
