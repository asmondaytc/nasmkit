---
tags: [example, layer/file, layer/io]
source: examples/wc.asm
---
# Example - wc

A `wc(1)` clone: it counts lines, words and bytes of each file named on the command line, or of standard input, and prints a total line when two or more files are given. Its output matches `LC_ALL=C wc` (the test suite checks this). No libc.

**Shows:** the buffered line reader from [[file.inc]] ([[reader_init]], [[read_line]]), a byte-scanning loop, counters in `.bss`, [[print_udec]] with memory operands, [[die]].

## Build and run

```sh
tools/nkbuild examples/wc.asm
examples/build/wc FILE...
some-command | examples/build/wc
```

`make run-wc` (or F5 in Lite XL) runs it without arguments: type some lines, then Ctrl+D.

```text
$ printf 'one\ntwo\n' > a.txt; printf 'three\n' > b.txt
$ examples/build/wc a.txt b.txt
2 2 8 a.txt
1 1 6 b.txt
3 3 14 total
$ printf 'hello world\nsecond line here\n' | examples/build/wc
2 5 29
$ examples/build/wc nope; echo "exit=$?"
wc: nope: No such file or directory
exit=1
```

The real `wc` pads the numbers into columns; this one separates them with one space.

## The source

The `_start` part is the same argument loop as [[Example - cat]]: open each file, call a subroutine with the descriptor, close it, report errors with [[eprint_errno]] and continue. The new parts are `count_fd` and `report`.

```nasm
%include "io.inc"
%include "file.inc"

section .bss
rd:      resb NkReader_size
lines:   resq 1                 ; counts for the current input
words:   resq 1
bytes:   resq 1
t_lines: resq 1                 ; totals
t_words: resq 1
t_bytes: resq 1
status:  resq 1
```

```nasm
; count_fd(fd) - fill lines/words/bytes for everything readable from fd
count_fd:
    push rbx
    push r12
    xor eax, eax
    mov [lines], rax
    mov [words], rax
    mov [bytes], rax
    reader_init rd, rdi
.line:
    read_line rd
    test rax, rax
    jz .done
    js .error
    add [lines], rcx            ; rcx = 1 when the line had a newline
    add [bytes], rdx
    add [bytes], rcx
    ; words: count starts of runs of non-blank characters
    mov rbx, rax                ; rbx = cursor
    lea r12, [rax + rdx]        ; r12 = end
    xor ecx, ecx                ; rcx = 1 while inside a word
.char:
    cmp rbx, r12
    jae .line
    movzx eax, byte [rbx]
    inc rbx
    cmp al, ' '
    je .blank
    cmp al, 9                   ; tab
    je .blank
    cmp al, 11                  ; vertical tab, form feed, CR
    jb .not_blank
    cmp al, 13
    jbe .blank
.not_blank:
    test ecx, ecx
    jnz .char
    mov ecx, 1
    inc qword [words]
    jmp .char
.blank:
    xor ecx, ecx
    jmp .char
.error:
    die "wc: read"
.done:
    pop r12
    pop rbx
    ret
```

```nasm
; report(name or 0) - " lines words bytes name"
report:
    push rbx
    mov rbx, rdi
    print_udec qword [lines]
    print_lit " "
    print_udec qword [words]
    print_lit " "
    print_udec qword [bytes]
    test rbx, rbx
    jz .nl
    print_lit " "
    print_cstr rbx
.nl:
    print_nl
    pop rbx
    ret
```

The full file is `examples/wc.asm` (156 lines).

## Walkthrough

### The reader
```nasm
rd:      resb NkReader_size
```
An `NkReader` is a structure defined in [[file.inc]]: the file descriptor, a read position, the number of valid bytes and a 64 KiB buffer. `NkReader_size` is the size NASM computes from the `struc`. Putting it in `.bss` costs nothing in the executable.

### Setting up the reader
```nasm
    reader_init rd, rdi
```
[[reader_init]] sets up the reader `rd` on the file descriptor that `count_fd` received in `rdi`. Passing `rdi` as the second argument is safe even though the macro loads `rdi` itself: macro arguments are pushed before any register is loaded ([[How Macro Arguments Are Passed]]). The macro calls [[nk_reader_init]].

### One line at a time
```nasm
    read_line rd
    test rax, rax
    jz .done
    js .error
```
[[read_line]] returns the next line: `rax` = address of the first byte, `rdx` = length without the newline, `rcx` = 1 if a newline ended the line, 0 for a last line with no newline. `rax` = 0 means end of input; a negative `rax` is `-errno`. The line stays valid until the next `read_line`.

### Counting lines and bytes
`wc` counts newline characters, not lines, so a last line without a newline does not add to the line count. `add [lines], rcx` does exactly that. The byte count is the line length plus the newline: `rdx + rcx`.

### Counting words
A word starts wherever a non-blank byte follows a blank one (or the start of the line). `rcx` remembers "inside a word". Blank bytes are space, tab (9) and 11-13 (vertical tab, form feed, carriage return); newline (10) never appears because `read_line` strips it. `rbx` and `r12` hold the cursor and end because they are not clobbered by anything in the loop, and `count_fd` saves them on entry.

### Errors
A read error (for example a directory given as a file) goes to [[die]], which prints `wc: read: <message> (errno N)` and exits with status 1. `die` expects `-errno` in `rax`, which is exactly what `read_line` returned.

### Printing counts from memory
[[print_udec]] accepts `qword [lines]` directly. `report` keeps the name in `rbx` because each `print_*` macro clobbers `rdi` and the other caller-saved registers ([[Clobbered Registers]]). A name of 0 (stdin) prints no name.

### Totals
After the loop, `_start` prints a `total` line only if `argc >= 3` (two or more files), the same rule as `wc`.

## Things to try

1. Add the length of the longest line (`wc -L`): track the largest `rdx`.
2. Print the numbers in right-aligned columns. Count the digits of each number (divide by 10 in a loop), then print spaces before it.
3. Add options `-l`, `-w`, `-c` that select which counts are printed. Check `argv[1]` with `cmp word [rbx], '-l'` and also check the NUL after it.
4. Replace the reader with [[read_file]] and [[next_line]], then compare the speed on a large file with `time`. The reader works on pipes and files of any size; `read_file` needs the whole file in memory.
5. Count UTF-8 characters (`wc -m`): count every byte that is not a continuation byte (`and al, 0xC0` / `cmp al, 0x80`).

## See also
- [[Recipe - Read a File Line by Line]]
- [[nk_read_line]]: the routine behind `read_line`
- [[Example - cat]]
- [[next_line]]: lines of a buffer already in memory
