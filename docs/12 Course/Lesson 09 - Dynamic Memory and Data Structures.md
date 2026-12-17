---
tags: [course, lesson]
---
# Lesson 09 - Dynamic Memory and Data Structures

**Goal:** use memory whose size you only know while the program runs, build a linked list by hand, and use nasmkit's growable arrays (`vec`) and hash maps (`map`) to solve real problems.

**You need:** [[Lesson 06 - Functions and the Stack]] (procs), [[Lesson 08 - Text In, Text Out]] (reading words).

The programs are in `course/09-data-structures/`.

## 1. The heap: asking for memory while running

`.bss` sizes are fixed when you assemble. When the size depends on the input, ask for memory while running: [[mem_alloc]] returns the address of a new block (or 0 if there is none), [[mem_realloc]] makes a block bigger (keeping its contents, perhaps at a new address), [[mem_free]] gives it back.

The usual pattern for "an unknown number of things" is to **double** the block whenever it is full:

```nasm
; grow.asm - lesson 9: a buffer that grows as needed (mem_alloc, mem_realloc)
; Stores the squares 1, 4, 9, ... in a heap block that doubles in size
; whenever it is full.

%include "proc.inc"
%include "fmt.inc"
%include "heap.inc"

section .text
global _start

_start:
    mov r14, 4                  ; capacity, in numbers
    mov rax, r14
    shl rax, 3                  ; bytes
    mem_alloc rax
    .if rax == 0
        fail "out of memory"
    .endif
    mov r12, rax                ; the block
    xor ebx, ebx                ; how many stored
    .while rbx < 1000
        .if rbx == r14          ; full: double it
            shl r14, 1
            mov rax, r14
            shl rax, 3
            mem_realloc r12, rax        ; may move: use the new address
            .if rax == 0
                fail "out of memory"
            .endif
            mov r12, rax
            print "grew to %d numbers\n", r14
        .endif
        lea rax, [rbx + 1]
        imul rax, rax
        mov [r12 + rbx*8], rax
        inc rbx
    .endw
    ; the contents survived every move
    xor eax, eax
    xor ecx, ecx
    .while rcx < rbx
        add rax, [r12 + rcx*8]
        inc rcx
    .endw
    mov r13, rax
    mem_size r12
    print "%d squares, sum %d, block holds %d bytes\n", rbx, r13, rax
    mem_free r12
    sys_exit 0
```

```text
grew to 8 numbers
grew to 16 numbers
grew to 32 numbers
grew to 64 numbers
grew to 128 numbers
grew to 256 numbers
grew to 512 numbers
grew to 1024 numbers
1000 squares, sum 333833500, block holds 12272 bytes
```

Doubling means only 8 moves for 1000 numbers. The important line is `mov r12, rax` after `mem_realloc`: the block **may have moved**, and the old address is no longer valid. The sum shows all 1000 values survived every move; [[mem_size]] shows the block is a little bigger than asked (sizes are rounded up). nasmkit's heap needs no C library; how it works is in [[heap.inc]].

## 2. A linked list, by hand

A linked list is a chain of small blocks, each holding a value and the address of the next one (0 at the end). Adding at the front is two stores; reversing just turns the arrows around:

```nasm
; linked_list.asm - lesson 9: a singly linked list, by hand
; Each node is a 16-byte heap block: the value, then the next node (0 = end).

%include "proc.inc"
%include "fmt.inc"
%include "heap.inc"

struc Node
  .value: resq 1
  .next:  resq 1
endstruc

section .bss
head:   resq 1                  ; first node, 0 = empty list

section .text
global _start

; push(value) - a new node at the front
proc push, value
    mem_alloc Node_size
    .if rax == 0
        fail "out of memory"
    .endif
    mov rcx, [value]
    mov [rax + Node.value], rcx
    mov rcx, [head]
    mov [rax + Node.next], rcx  ; the old first node comes after it
    mov [head], rax
endproc

proc show
    uses rbx
    mov rbx, [head]
    print "list:"
    .while rbx != 0
        print " %d", qword [rbx + Node.value]
        mov rbx, [rbx + Node.next]
    .endw
    print "\n"
endproc

; reverse() - turn the arrows around, no copying
proc reverse
    xor eax, eax                ; previous
    mov rcx, [head]             ; current
    .while rcx != 0
        mov rdx, [rcx + Node.next]
        mov [rcx + Node.next], rax
        mov rax, rcx
        mov rcx, rdx
    .endw
    mov [head], rax
endproc

; free_all() - give every node back
proc free_all
    uses rbx, r12
    mov rbx, [head]
    .while rbx != 0
        mov r12, [rbx + Node.next]  ; read next BEFORE freeing the node
        mem_free rbx
        mov rbx, r12
    .endw
    mov qword [head], 0
endproc

_start:
    mov rbx, 1
    .while rbx <= 5
        mov rax, rbx
        imul rax, 10
        invoke push, rax
        inc rbx
    .endw
    invoke show
    invoke reverse
    invoke show
    invoke free_all
    invoke show
    sys_exit 0
```

```text
list: 50 40 30 20 10
list: 10 20 30 40 50
list:
```

`struc Node` gives names to the offsets (`Node.value` = 0, `Node.next` = 8, `Node_size` = 16): see [[Structures and Alignment]]. The names are only numbers to NASM: it does not know that `.value` is 8 bytes, and would let you store 4 or 1 there. [[nklint]], which every build runs, does know, from the `resq`: write `mov [rax + Node.value], ecx` and the build says

```text
linked_list.asm:26: warning: writes 4 of the 8 bytes of Node.value (the other 4 keep their old value) [nklint]
```

A store larger than the field (8 bytes into a `resb 1`) is worse: it overwrites the next field, and nklint names that field; lesson 15 shows that warning finding a real bug. nklint also follows which struct a register points to (here `rax` after `mem_alloc Node_size`): a field of another struct used through it is reported too ([[nklint#Pointer types: the right struct]]). In `free_all`, the next address is read **before** the node is freed: reading a block after freeing it is a classic bug (and nasmkit stops the program if you free the same block twice).

## 3. vec: an array that grows

[[vec_init]] `V, ESIZE` sets up a growable array of items of ESIZE bytes; [[vec_push]] appends, [[vec_at]] gives the address of an item, [[vec_pop]] removes the last. The items lie one after another, so `[V + Vec.data]` is an ordinary array you can index yourself, as the insertion sort does:

```nasm
; vec_sort.asm - lesson 9: a growable array (vec) and insertion sort

%include "proc.inc"
%include "fmt.inc"
%include "vec.inc"

section .data
data:   dq 42, -7, 1000, 0, 13, -7, 5, 99, 3
ndata   equ ($ - data) / 8

section .bss
v:      resb Vec_size

section .text
global _start

proc show
    uses rbx
    xor ebx, ebx
    .while rbx u< [v + Vec.len]
        vec_at v, rbx
        print " %d", qword [rax]
        inc rbx
    .endw
    print "\n"
endproc

; insertion sort: take each item and move it left past every bigger one
proc sort
    uses rbx, r12, r13
    mov r12, [v + Vec.data]
    mov rbx, 1
    .while rbx u< [v + Vec.len]
        mov r13, [r12 + rbx*8]          ; the item to place
        mov rcx, rbx
        .while rcx > 0
            mov rax, [r12 + rcx*8 - 8]
            .break rax <= r13
            mov [r12 + rcx*8], rax      ; shift the bigger one right
            dec rcx
        .endw
        mov [r12 + rcx*8], r13
        inc rbx
    .endw
endproc

_start:
    vec_init v, 8
    xor ebx, ebx
    .while rbx < ndata
        vec_push v, qword [data + rbx*8]
        inc rbx
    .endw
    print "before:"
    invoke show
    invoke sort
    print "after: "
    invoke show
    print "%d items, room for %d\n", qword [v + Vec.len], qword [v + Vec.cap]
    vec_free v
    sys_exit 0
```

```text
before: 42 -7 1000 0 13 -7 5 99 3
after:  -7 -7 0 3 5 13 42 99 1000
9 items, room for 16
```

Insertion sort takes each item and slides it left past every bigger one. It is simple and fine for a few thousand items.

## 4. map: find things by name

A hash map stores values under string keys and finds them again quickly, however many there are. [[map_set]] stores (replacing an old value), [[map_get]] returns the value and `rdx = 1` if the key exists, [[map_del]] removes, [[map_next]] visits every entry:

```nasm
; map_basics.asm - lesson 9: a hash map from names to numbers

%include "proc.inc"
%include "fmt.inc"
%include "map.inc"

section .bss
phone:  resb Map_size
iter:   resq 1

section .text
global _start

proc lookup, name
    map_get phone, qword [name]     ; rax = value, rdx = 1 if found
    .if rdx
        print "%-6s -> %d\n", qword [name], rax
    .else
        print "%-6s -> (not in the book)\n", qword [name]
    .endif
endproc

_start:
    map_init phone
    map_set phone, "alice", 5550101
    map_set phone, "bob", 5550202
    map_set phone, "carol", 5550303
    map_set phone, "bob", 5559999       ; setting again replaces
    invoke lookup, "bob"
    invoke lookup, "dave"
    map_del phone, "alice"
    invoke lookup, "alice"
    print "%d names in the book\n", qword [phone + Map.count]
    ; every entry, in no particular order
    mov qword [iter], 0
    .while 1
        map_next phone, iter            ; rax = key, rdx = value
        .break rax == 0
        print "  %s: %d\n", rax, rdx
    .endw
    map_free phone
    sys_exit 0
```

```text
bob    -> 5559999
dave   -> (not in the book)
alice  -> (not in the book)
2 names in the book
  carol: 5550303
  bob: 5559999
```

The order of [[map_next]] is the order of the internal table, not alphabetical or insertion order: sort the entries yourself when the order matters (exercise 1). Keys are copied into the map, so your own buffer can change afterwards. [[map_slot]] and [[map_slotn]] return the **address** of a value (adding the key with value 0 if new), which makes counting one instruction: `inc qword [rax]`.

## Exercises

1. **Word frequencies.** Read text from stdin and print how many different words it has and the five most frequent, with their counts. A word is a run of letters; `The` and `the` are the same word. Ties go in alphabetical order.
2. **RPN calculator.** Each input line is an expression in reverse Polish notation: `3 4 + 2 *` means (3 + 4) × 2. Numbers go on a stack (a `vec`); an operator takes the top two numbers and pushes the result. Report: an unknown word, an operator without two numbers, division by zero, numbers left over at the end.
3. **Unique lines.** Print each input line the first time it appears, and drop repeats. At the end, report (on stderr) how many lines were read and how many duplicates dropped.

## Solutions

### 1. Word frequencies

```nasm
; sol1_wordfreq.asm - lesson 9, exercise 1: the most frequent words
; Reads text from stdin; words are runs of letters, compared without case.
; Prints the 5 most frequent (ties in alphabetical order).

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"
%include "map.inc"
%include "vec.inc"

%define TOP 5

struc Entry                     ; for sorting: a word and its count
  .name:  resq 1
  .count: resq 1
endstruc

section .bss
rd:     resb NkReader_size
counts: resb Map_size
list:   resb Vec_size
iter:   resq 1
wordbuf: resb 128                       ; (not "word": that is a NASM keyword)

section .text
global _start

; count_words(line, len) - every run of letters is a word
proc count_words, line, len
    uses rbx, r12, r13
    mov rbx, [line]
    mov r12, rbx
    add r12, [len]                      ; end
    .while rbx u< r12
        xor r13d, r13d                  ; letters in the current word
        .while rbx u< r12
            movzx eax, byte [rbx]
            or al, 0x20                 ; lower case (only matters for letters)
            .break al u< 'a' || al u> 'z'
            .if r13 u< 127
                mov [wordbuf + r13], al
                inc r13
            .endif
            inc rbx
        .endw
        .if r13 > 0
            map_slotn counts, wordbuf, r13 ; rax = address of the count
            inc qword [rax]
        .else
            inc rbx                     ; skip one non-letter
        .endif
    .endw
endproc

; before(a, b) -> rax = 1 if entry a sorts before entry b
proc before, a, b
    mov rax, [a]
    mov rcx, [b]
    mov rdx, [rax + Entry.count]
    .if rdx > [rcx + Entry.count]
        return 1
    .elseif rdx < [rcx + Entry.count]
        return 0
    .endif
    str_cmp qword [rax + Entry.name], qword [rcx + Entry.name]
    .if rax < 0
        return 1
    .endif
    return 0
endproc

_start:
    map_init counts
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        invoke count_words, rax, rdx
    .endw
    ; copy the map into a vec of entries
    vec_init list, Entry_size
    mov qword [iter], 0
    .while 1
        map_next counts, iter
        .break rax == 0
        mov r12, rax
        mov r13, rdx
        vec_add list
        mov [rax + Entry.name], r12
        mov [rax + Entry.count], r13
    .endw
    ; insertion sort, swapping whole 16-byte entries
    mov r12, [list + Vec.data]
    mov rbx, 1
    .while rbx u< [list + Vec.len]
        mov rcx, rbx
        .while rcx > 0
            mov r13, rcx
            shl r13, 4
            add r13, r12                ; entry rcx
            lea r14, [r13 - Entry_size] ; entry rcx - 1
            push rcx
            invoke before, r13, r14
            pop rcx
            .break rax == 0
            mov rax, [r13]              ; swap the two entries
            mov rdx, [r14]
            mov [r13], rdx
            mov [r14], rax
            mov rax, [r13 + 8]
            mov rdx, [r14 + 8]
            mov [r13 + 8], rdx
            mov [r14 + 8], rax
            dec rcx
        .endw
        inc rbx
    .endw
    print "%d different words\n", qword [list + Vec.len]
    xor ebx, ebx
    .while rbx u< [list + Vec.len] && rbx < TOP
        vec_at list, rbx
        print "%5d  %s\n", qword [rax + Entry.count], qword [rax + Entry.name]
        inc rbx
    .endw
    sys_exit 0
```

Input:

```text
The cat sat on the mat. The dog sat on the log.
A cat and a dog: THE END!
"The end," said the cat.
```

```text
11 different words
    7  the
    3  cat
    2  a
    2  dog
    2  end
```

The work is in three steps: count with `map_slotn` + `inc qword [rax]`; copy the map into a `vec` of (word, count) entries with [[vec_add]]; sort that `vec`. `or al, 0x20` makes an ASCII letter lower-case and leaves the test simple. The buffer is called `wordbuf`, not `word`: **`word` is a NASM keyword** and cannot be a label.

### 2. RPN calculator

```nasm
; sol2_rpn.asm - lesson 9, exercise 2: a reverse Polish calculator
; Each line is numbers and operators: "3 4 + 2 *" is (3 + 4) * 2. Numbers
; go on a stack (a vec); an operator takes the top two and pushes the result.

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "str.inc"
%include "vec.inc"

section .bss
rd:     resb NkReader_size
stack:  resb Vec_size
line:   resb 256
cursor: resq 1

section .text
global _start

; pop2() -> rax = second from the top, rdx = top; rcx = 0 if there were
; fewer than two numbers
proc pop2
    uses rbx
    .if qword [stack + Vec.len] u< 2
        xor ecx, ecx
        return 0
    .endif
    vec_pop stack
    mov rbx, [rax]                      ; top
    vec_pop stack
    mov rax, [rax]
    mov rdx, rbx
    mov ecx, 1
endproc

; evaluate() - the expression in line[]; prints the result or a problem
proc evaluate
    uses rbx, r12, r13
    vec_clear stack
    lea rax, [line]
    mov [cursor], rax
    .while 1
        next_token cursor, " \t"
        .if rax == 0
            .break
        .endif
        mov r12, rax
        mov r13, rdx
        parse_sdec r12
        lea rcx, [r12 + r13]
        .if rdx == rcx                  ; a number: push it
            vec_push stack, rax
            .continue
        .endif
        .if r13 != 1
            print "unknown word '%S'\n", r12, r13
            return 0
        .endif
        movzx ebx, byte [r12]           ; operator
        .if rbx != '+' && rbx != '-' && rbx != '*' && rbx != '/'
            print "unknown word '%S'\n", r12, r13
            return 0
        .endif
        invoke pop2
        .if rcx == 0                    ; nklint: ok (pop2's own rule: rcx = ok flag)
            print "'%c' needs two numbers\n", rbx
            return 0
        .endif
        .if rbx == '+'
            add rax, rdx
        .elseif rbx == '-'
            sub rax, rdx
        .elseif rbx == '*'
            imul rax, rdx
        .elseif rbx == '/'
            .if rdx == 0
                print "division by zero\n"
                return 0
            .endif
            mov rcx, rdx
            cqo
            idiv rcx
        .endif
        vec_push stack, rax
    .endw
    mov rax, [stack + Vec.len]
    .if rax == 0
        return 0                        ; empty line
    .elseif rax != 1
        print "%d numbers left over: missing operators\n", rax
        return 0
    .endif
    vec_at stack, 0
    print "%d\n", qword [rax]
endproc

_start:
    vec_init stack, 8
    reader_init rd, STDIN
    .while 1
        read_line rd
        .break rax == 0
        .if rdx u> 255
            mov rdx, 255
        .endif
        mov rbx, rdx
        mem_copy line, rax, rdx
        mov byte [line + rbx], 0
        invoke evaluate
    .endw
    sys_exit 0
```

Input:

```text
3 4 + 2 *
5 1 2 + 4 * + 3 -
2 3 4
1 +
10 0 /
7 x +
100 7 /
-6 -7 *
```

```text
14
14
3 numbers left over: missing operators
'+' needs two numbers
division by zero
unknown word 'x'
14
42
```

The operator is checked **before** anything is taken off the stack, so `7 x +` reports the real problem (`x`) and not a misleading "needs two numbers". [[vec_pop]] returns the address of the removed item, which stays readable until the next push.

### 3. Unique lines

```nasm
; sol3_unique.asm - lesson 9, exercise 3: print each line once
; Lines are printed the first time they appear; a map remembers the lines
; already seen (the key is the line itself, given as pointer + length).

%include "proc.inc"
%include "fmt.inc"
%include "file.inc"
%include "map.inc"

section .bss
rd:     resb NkReader_size
seen:   resb Map_size

section .text
global _start

_start:
    map_init seen
    reader_init rd, STDIN
    xor r12d, r12d                      ; lines read
    xor r13d, r13d                      ; duplicates dropped
    .while 1
        read_line rd
        .break rax == 0
        inc r12
        mov rbx, rax
        mov r14, rdx
        map_slotn seen, rbx, r14        ; rax = count slot, rdx = 1 if new
        inc qword [rax]
        .if rdx
            print "%S\n", rbx, r14
        .else
            inc r13
        .endif
    .endw
    eprint "%d lines, %d duplicates dropped\n", r12, r13
    sys_exit 0
```

Input:

```text
apple
banana
apple
cherry
banana
apple

date
```

```text
apple
banana
cherry

date
9 lines, 4 duplicates dropped
```

[[map_slotn]] takes the key as pointer and length, so the line from [[read_line]] can be used directly, and its `rdx = 1` says "this key is new". The empty line counts as a line like any other. The summary goes to stderr so that the output itself is only the unique lines (and could be piped on).

## Going further

- [[heap.inc]], [[vec.inc]], [[map.inc]]: how they work, and their limits.
- Memory bugs: run a program with `NK_HEAP_DEBUG=1` and a use after free or a write past a block crashes at the bad line ([[heap.inc#Debug mode: NK_HEAP_DEBUG=1]]).
- [[Recipe - Count Words with a Map]] and [[Recipe - Dynamic Arrays]].
- [[Recipe - Allocate Memory]]: `mmap`, `brk` and the heap compared.

Next: [[Lesson 10 - The Terminal]]
