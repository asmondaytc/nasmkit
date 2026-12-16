; =============================================================================
;  lib/regex.asm - regular expressions for regex.inc                 (nasmkit)
; =============================================================================
;  Regex *nk_regex_compile(pattern, flags)   0 on error: rdx = message,
;                                             rcx = offset in the pattern
;  void nk_regex_free(re)
;  long nk_regex_search(re, buf, len)         rax 1/0, rdx start, rcx end
;  long nk_regex_search_from(re, buf, len, from)
;  long nk_regex_exec(re, buf, len, from, caps)   caps: 2*(groups+1) qwords
;  long nk_regex_match(re, cstr)              whole string
;  long nk_regex_groups(re)
;  long nk_regex_find_line(re, buf, len)      rax 1/0, rdx line start, rcx end
;  char *nk_regex_literal(re)                 rdx = length, rcx = 1 if exact
;
;  How it works
;  1. A recursive-descent parser turns the pattern into a tree of nodes
;     (Node, 32 bytes each; sequences and alternatives keep their children
;     in a linked list, so a long pattern does not make a deep tree).
;  2. The tree is compiled to a program for a Pike VM (Inst, 16 bytes):
;     CHAR, CHARI (letter in either case), CLASS (a 256-bit set), MATCH,
;     SPLIT x, y (try x first, then y), JMP, SAVE slot, ASSERT kind. A
;     counted repeat x{2,4} is written out: x x (x (x)?)?. A loop whose
;     body can match empty gets the body twice, for Python's rule "an
;     optional iteration that took no byte is the last one" (see cnode).
;  3. The search runs all threads of the program in step over the text
;     (Russ Cox, "Regular Expression Matching: the Virtual Machine
;     Approach"). A thread list is a sparse set, so each instruction is in
;     a list at most once per text position: time O(text * program).
;     Threads are kept in priority order, and a MATCH cuts the threads
;     behind it: that gives leftmost-first results with the same groups as
;     a backtracking matcher like Python's.
;  Speed-ups: a byte every match must start with is found with mem_chr
;  (else a 256-entry table) while no thread runs; the longest piece of
;  plain text every match contains is looked for first with mem_find (no
;  copy of it: no match), and a pattern that is only such text needs no VM.
;
;  The compiled Regex is never written to by a search: all working memory
;  (thread lists, captures) is per call, on the stack up to 32 KiB, else
;  from the heap. So threads can share one handle.
;  System V ABI; rbx, rbp, r12-r15 preserved; DF stays clear. No libc.
; =============================================================================

%define NASMKIT_BUILDING_LIB
%include "syscalls.inc"
%include "regex.inc"

default rel

extern nk_mem_alloc, nk_mem_alloc_zero, nk_mem_free, nk_mem_realloc
extern nk_mem_find, nk_mem_find_nocase, nk_mem_chr, nk_mem_rchr, nk_strlen

%define MAX_DEPTH      1000             ; nesting of ( ) groups
%define SCRATCH_STACK  32768            ; bigger work areas come from the heap
%define LIT_MAX        255
%define DFA_MAX_INST   512              ; bigger programs: find_line uses the VM
%define DFA_AREA       65536            ; DFA states (on the stack)
%define DFA_HASH       1024             ; buckets

; instructions (Inst: op, x, y, link: 4 dwords)
%define OP_CHAR    0                    ; x = byte
%define OP_CHARI   1                    ; x = lowercase letter, either case
%define OP_CLASS   2                    ; x = class number
%define OP_MATCH   3
%define OP_SPLIT   4                    ; x first, y second
%define OP_JMP     5                    ; x
%define OP_SAVE    6                    ; x = capture slot
%define OP_ASSERT  7                    ; x = A_*
%define I_OP       0
%define I_X        4
%define I_Y        8
%define I_LINK     12                   ; only while compiling

%define A_BOT      0                    ; start of the text
%define A_EOT      1                    ; end of the text
%define A_BOL      2                    ; start of a line
%define A_EOL      3                    ; end of a line
%define A_WORDB    4                    ; \b
%define A_NWORDB   5                    ; \B
%define A_EOTNL    6                    ; $: the end, or before a final '\n'

; tree nodes (32 bytes)
%define NT_EMPTY   0
%define NT_CHAR    1                    ; a = byte, b = 1: letter, either case
%define NT_CLASS   2                    ; a = class number
%define NT_ASSERT  3                    ; a = A_*
%define NT_CAT     4                    ; a = first child (list via next)
%define NT_ALT     5                    ; a = first child
%define NT_GROUP   6                    ; a = child, b = group number
%define NT_REPEAT  7                    ; a = child, min, max (-1: no limit)
%define N_TYPE     0
%define N_A        4
%define N_NEXT     8
%define N_B        12
%define N_MIN      16
%define N_MAX      20
%define N_GREEDY   24
%define N_LAST     28                   ; last child of a CAT / ALT

; the predefined classes (numbers 0..6 in every regex)
%define C_DOT      0
%define C_D        1
%define C_ND       2
%define C_W        3
%define C_NW       4
%define C_S        5
%define C_NS       6
%define NPREDEF    7

%define MODE_FULL  1                    ; vm_call: whole text, from 0

; the compiled regex (one block: this header, the program, the classes)
struc Regex
  .ninst:     resq 1
  .prog:      resq 1
  .cls:       resq 1
  .ngroups:   resq 1
  .flags:     resq 1
  .nullable:  resq 1    ; can match the empty string: no skipping ahead
  .anchored:  resq 1    ; starts with ^ (not multiline) or \A
  .firstbyte: resq 1    ; the only byte a match can start with, or -1
  .litlen:    resq 1    ; the text every match contains
  .exact:     resq 1    ; 1: the pattern is just that text
  .nbclass:   resq 1    ; byte classes for the DFA (0: no DFA, too big)
  .wordb:     resq 1    ; 1 if the program has \b or \B
  .bclass:    resb 256  ; byte -> its class: bytes no instruction can
                        ; tell apart share a class (one DFA column)
  .first:     resb 256  ; bytes a match can start with
  .lit:       resb 256
endstruc

; the compiler's state (heap)
struc RxC
  .pat:       resq 1
  .patlen:    resq 1
  .pos:       resq 1
  .flags:     resq 1
  .nodes:     resq 1
  .nnodes:    resq 1
  .nodecap:   resq 1
  .cls:       resq 1
  .ncls:      resq 1
  .clscap:    resq 1
  .ngroups:   resq 1
  .depth:     resq 1
  .prog:      resq 1
  .ninst:     resq 1
  .progcap:   resq 1
  .errmsg:    resq 1
  .errpos:    resq 1
  .rsp:       resq 1    ; stack pointer to return to on an error
  .epos:      resq 1    ; where the current escape starts
  .rpos:      resq 1    ; where the current class item starts
  .qmin:      resq 1
  .qmax:      resq 1
  .runlen:    resq 1
  .bestlen:   resq 1
  .exact:     resq 1
  .tmp:       resb 32   ; the class being parsed
  .run:       resb 256
  .best:      resb 256
endstruc

; a search's state (stack)
%define L_CNT      0
%define L_SPARSE   8
%define L_DENSE    16
%define L_CAPS     24
struc Vm
  .h:         resq 1
  .prog:      resq 1
  .cls:       resq 1
  .buf:       resq 1
  .len:       resq 1
  .from:      resq 1
  .mode:      resq 1
  .k:         resq 1    ; capture slots kept per thread (0: yes/no only)
  .out:       resq 1
  .n:         resq 1
  .matched:   resq 1
  .stack:     resq 1
  .cur:       resq 1
  .mcaps:     resq 1
  .heap:      resq 1
  .l0:        resq 4
  .l1:        resq 4
endstruc

section .rodata
e_nomem:     db "out of memory", 0
e_paren:     db "missing )", 0
e_unmatched: db "unmatched )", 0
e_bracket:   db "missing ]", 0
e_nothing:   db "nothing to repeat", 0
e_multi:     db "multiple repeat", 0
e_count:     db "repeat count too big (max 1000)", 0
e_minmax:    db "repeat min is greater than max", 0
e_range:     db "bad range in [ ]", 0
e_escape:    db "bad escape", 0
e_hex:       db "bad \x escape (needs two hex digits)", 0
e_trailing:  db "pattern ends with \", 0
e_backref:   db "backreferences are not supported", 0
e_group:     db "unknown (? group (only (?: is supported)", 0
e_deep:      db "too deeply nested", 0
e_big:       db "pattern too big", 0

section .data
; a test hook: 0 makes regex_find_line use the VM for every line (tests
; compare the two)
global nk_regex_use_dfa
nk_regex_use_dfa: dq 1

section .text
global nk_regex_compile, nk_regex_free, nk_regex_search, nk_regex_search_from
global nk_regex_exec, nk_regex_match, nk_regex_groups, nk_regex_find_line
global nk_regex_literal

; =============================================================================
;  Compiling
; =============================================================================

; -----------------------------------------------------------------------------
; nk_regex_compile(pattern, flags) -> rax = Regex* or 0 (rdx = message,
;                                     rcx = offset)
; -----------------------------------------------------------------------------
nk_regex_compile:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov r12, rdi
    mov r13, rsi
    mov edi, RxC_size
    call nk_mem_alloc_zero
    test rax, rax
    jz .nomem_early
    mov rbx, rax
    mov [rbx + RxC.pat], r12
    and r13d, REGEX_ICASE | REGEX_MULTILINE
    mov [rbx + RxC.flags], r13
    mov rdi, r12
    call nk_strlen
    mov [rbx + RxC.patlen], rax
    mov [rbx + RxC.rsp], rsp
    ; nodes: 3 per pattern byte is more than enough (checked anyway)
    lea rcx, [rax + rax*2 + 8]
    mov [rbx + RxC.nodecap], rcx
    mov rdi, rcx
    shl rdi, 5
    call nk_mem_alloc
    test rax, rax
    jz fail_nomem
    mov [rbx + RxC.nodes], rax
    ; classes: the predefined ones + at most one per 2 pattern bytes
    mov rcx, [rbx + RxC.patlen]
    add rcx, NPREDEF + 1
    mov [rbx + RxC.clscap], rcx
    mov rdi, rcx
    shl rdi, 5
    call nk_mem_alloc_zero
    test rax, rax
    jz fail_nomem
    mov [rbx + RxC.cls], rax
    mov qword [rbx + RxC.progcap], 64
    mov edi, 64 * 16
    call nk_mem_alloc
    test rax, rax
    jz fail_nomem
    mov [rbx + RxC.prog], rax
    call make_predef
    ; parse
    call parse_alt
    mov r12d, eax                       ; the root
    mov rax, [rbx + RxC.pos]
    cmp rax, [rbx + RxC.patlen]
    jae .parsed
    lea rsi, [e_unmatched]              ; only a ')' stops parse_alt early
    jmp fail_here
.parsed:
    ; compile: SAVE 0, the pattern, SAVE 1, MATCH
    mov edi, OP_SAVE
    xor esi, esi
    xor edx, edx
    call emit
    mov edi, r12d
    call cnode
    mov edi, OP_SAVE
    mov esi, 1
    xor edx, edx
    call emit
    mov edi, OP_MATCH
    xor esi, esi
    xor edx, edx
    call emit
    ; the required text
    mov qword [rbx + RxC.exact], 1
    mov edi, r12d
    call lit_walk
    call end_run
    cmp qword [rbx + RxC.bestlen], 0
    jne .lit_ok
    mov qword [rbx + RxC.exact], 0
.lit_ok:
    ; the handle: header, program, classes
    mov rdi, [rbx + RxC.ninst]
    shl rdi, 4
    mov rax, [rbx + RxC.ncls]
    shl rax, 5
    add rdi, rax
    add rdi, Regex_size
    call nk_mem_alloc_zero
    test rax, rax
    jz fail_nomem
    mov r12, rax
    mov rcx, [rbx + RxC.ninst]
    mov [r12 + Regex.ninst], rcx
    lea rdi, [r12 + Regex_size]
    mov [r12 + Regex.prog], rdi
    mov rsi, [rbx + RxC.prog]
    shl rcx, 1                          ; 16 bytes = 2 qwords each
    rep movsq
    mov [r12 + Regex.cls], rdi
    mov rsi, [rbx + RxC.cls]
    mov rcx, [rbx + RxC.ncls]
    shl rcx, 2
    rep movsq
    mov rax, [rbx + RxC.ngroups]
    mov [r12 + Regex.ngroups], rax
    mov rax, [rbx + RxC.flags]
    mov [r12 + Regex.flags], rax
    mov rax, [rbx + RxC.exact]
    mov [r12 + Regex.exact], rax
    mov rcx, [rbx + RxC.bestlen]
    mov [r12 + Regex.litlen], rcx
    lea rsi, [rbx + RxC.best]
    lea rdi, [r12 + Regex.lit]
    rep movsb
    ; anchored: the first instruction after SAVE 0 is ASSERT BOT
    mov rsi, [r12 + Regex.prog]
    cmp dword [rsi + 16 + I_OP], OP_ASSERT
    jne .not_anch
    cmp dword [rsi + 16 + I_X], A_BOT
    jne .not_anch
    mov qword [r12 + Regex.anchored], 1
.not_anch:
    mov rdi, r12
    call analyze_first
    test rax, rax
    jnz .classes
    mov rdi, r12
    call nk_mem_free
    jmp fail_nomem
.classes:
    cmp qword [r12 + Regex.ninst], DFA_MAX_INST
    ja .ok
    mov rdi, r12
    call make_bclasses
.ok:
    call free_cs
    mov rdi, rbx
    call nk_mem_free
    mov rax, r12
    jmp .ret
.nomem_early:
    lea rdx, [e_nomem]
    xor ecx, ecx
    xor eax, eax
.ret:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; error exits: rsp goes back to the level of nk_regex_compile's body
fail_nomem:
    lea rsi, [e_nomem]
    xor edx, edx
    jmp fail_at
fail_here:                              ; rsi = message, at the current pos
    mov rdx, [rbx + RxC.pos]
fail_at:                                ; rsi = message, rdx = offset
    mov [rbx + RxC.errmsg], rsi
    mov [rbx + RxC.errpos], rdx
    mov rsp, [rbx + RxC.rsp]
    call free_cs
    mov rdx, [rbx + RxC.errmsg]
    mov rcx, [rbx + RxC.errpos]
    mov rdi, rbx
    push rdx
    push rcx
    call nk_mem_free
    pop rcx
    pop rdx
    xor eax, eax
    jmp nk_regex_compile.ret

; free_cs: the compiler's arrays (not RxC itself: fail_at still reads it)
free_cs:
    mov rdi, [rbx + RxC.nodes]
    call nk_mem_free
    mov rdi, [rbx + RxC.cls]
    call nk_mem_free
    mov rdi, [rbx + RxC.prog]
    call nk_mem_free
    xor eax, eax
    mov [rbx + RxC.nodes], rax
    mov [rbx + RxC.cls], rax
    mov [rbx + RxC.prog], rax
    ret

; set_range: bits lo..hi of the 256-bit set at rdi (esi = lo, edx = hi)
set_range:
    cmp esi, edx
    ja .done
    bts [rdi], esi
    inc esi
    jmp set_range
.done:
    ret

; invert the 256-bit set at rdi
invert_set:
    not qword [rdi]
    not qword [rdi + 8]
    not qword [rdi + 16]
    not qword [rdi + 24]
    ret

; make_predef: classes 0..6 ( . \d \D \w \W \s \S )
make_predef:
    mov rdi, [rbx + RxC.cls]             ; . = all but \n
    call invert_set
    btr qword [rdi], 10
    add rdi, 32                         ; \d
    mov esi, '0'
    mov edx, '9'
    call set_range
    lea rsi, [rdi + 32]                 ; \D
    call copy_inverted
    add rdi, 64                         ; \w
    mov esi, '0'
    mov edx, '9'
    call set_range
    mov esi, 'A'
    mov edx, 'Z'
    call set_range
    mov esi, 'a'
    mov edx, 'z'
    call set_range
    mov eax, '_'
    bts [rdi], eax
    lea rsi, [rdi + 32]                 ; \W
    call copy_inverted
    add rdi, 64                         ; \s: \t \n \v \f \r and space
    mov esi, 9
    mov edx, 13
    call set_range
    bts qword [rdi], ' '
    lea rsi, [rdi + 32]                 ; \S
    call copy_inverted
    mov qword [rbx + RxC.ncls], NPREDEF
    ret
copy_inverted:                          ; [rsi] = not [rdi], 32 bytes
    mov rax, [rdi]
    not rax
    mov [rsi], rax
    mov rax, [rdi + 8]
    not rax
    mov [rsi + 8], rax
    mov rax, [rdi + 16]
    not rax
    mov [rsi + 16], rax
    mov rax, [rdi + 24]
    not rax
    mov [rsi + 24], rax
    ret

; =============================================================================
;  The parser (rbx = RxC). Each parse_* returns a node number in eax.
; =============================================================================

; peek -> eax = the byte at pos, or -1 at the end
peek:
    mov rax, [rbx + RxC.pos]
    cmp rax, [rbx + RxC.patlen]
    jae .end
    add rax, [rbx + RxC.pat]
    movzx eax, byte [rax]
    ret
.end:
    mov eax, -1
    ret

; new_node(edi = type) -> eax = number, rdx = address. a, next, last = -1.
; Clobbers rax, rcx, rdx.
new_node:
    mov rax, [rbx + RxC.nnodes]
    cmp rax, [rbx + RxC.nodecap]
    jae .full
    inc qword [rbx + RxC.nnodes]
    mov rdx, rax
    shl rdx, 5
    add rdx, [rbx + RxC.nodes]
    mov [rdx + N_TYPE], edi
    mov ecx, -1
    mov [rdx + N_A], ecx
    mov [rdx + N_NEXT], ecx
    mov [rdx + N_LAST], ecx
    xor ecx, ecx
    mov [rdx + N_B], ecx
    mov [rdx + N_MIN], ecx
    mov [rdx + N_MAX], ecx
    mov [rdx + N_GREEDY], ecx
    ret
.full:
    lea rsi, [e_big]
    jmp fail_here

; NODE reg64, number (a 32-bit register or dword in memory): its address
%macro NODE 2
    movsxd %1, %2
    shl %1, 5
    add %1, [rbx + RxC.nodes]
%endmacro

; add_child(edi = parent, esi = child). Clobbers rax, rcx, r8.
add_child:
    mov r8, [rbx + RxC.nodes]
    mov eax, edi
    shl rax, 5
    add rax, r8
    cmp dword [rax + N_A], -1
    jne .append
    mov [rax + N_A], esi
    mov [rax + N_LAST], esi
    ret
.append:
    mov ecx, [rax + N_LAST]
    shl rcx, 5
    mov [r8 + rcx + N_NEXT], esi
    mov [rax + N_LAST], esi
    ret

; alternatives: cat | cat | ...
parse_alt:
    push r12
    push r13
    mov rax, [rbx + RxC.depth]
    inc rax
    mov [rbx + RxC.depth], rax
    cmp rax, MAX_DEPTH
    ja .deep
    call parse_cat
    mov r12d, eax
    call peek
    cmp eax, '|'
    jne .done
    mov edi, NT_ALT
    call new_node
    mov r13d, eax
    mov edi, r13d
    mov esi, r12d
    call add_child
.more:
    call peek
    cmp eax, '|'
    jne .alt_done
    inc qword [rbx + RxC.pos]
    call parse_cat
    mov edi, r13d
    mov esi, eax
    call add_child
    jmp .more
.alt_done:
    mov r12d, r13d
.done:
    dec qword [rbx + RxC.depth]
    mov eax, r12d
    pop r13
    pop r12
    ret
.deep:
    lea rsi, [e_deep]
    jmp fail_here

; a sequence of repeated atoms, up to | or ) or the end
parse_cat:
    push r12
    push r13
    push r14
    mov r12d, -1                        ; the CAT node, once there are two
    mov r13d, -1                        ; the first item
.loop:
    call peek
    cmp eax, -1
    je .end
    cmp eax, '|'
    je .end
    cmp eax, ')'
    je .end
    call parse_repeat
    cmp r13d, -1
    jne .second
    mov r13d, eax
    jmp .loop
.second:
    cmp r12d, -1
    jne .add
    mov r14d, eax
    mov edi, NT_CAT
    call new_node
    mov r12d, eax
    mov edi, r12d
    mov esi, r13d
    call add_child
    mov eax, r14d
.add:
    mov edi, r12d
    mov esi, eax
    call add_child
    jmp .loop
.end:
    mov eax, r12d
    cmp eax, -1
    jne .ret
    mov eax, r13d
    cmp eax, -1
    jne .ret
    mov edi, NT_EMPTY
    call new_node
.ret:
    pop r14
    pop r13
    pop r12
    ret

; an atom and its quantifiers
parse_repeat:
    push r12
    push r13
    push r14
    call parse_atom
    mov r12d, eax                       ; the item
    xor r13d, r13d                      ; 1 once a quantifier was taken
.loop:
    mov r14, [rbx + RxC.pos]             ; where the quantifier starts
    call peek
    cmp eax, '*'
    je .star
    cmp eax, '+'
    je .plus
    cmp eax, '?'
    je .opt
    cmp eax, '{'
    jne .done
    call try_brace
    test eax, eax
    jz .done
    jmp .have
.star:
    mov qword [rbx + RxC.qmin], 0
    mov qword [rbx + RxC.qmax], -1
    jmp .adv
.plus:
    mov qword [rbx + RxC.qmin], 1
    mov qword [rbx + RxC.qmax], -1
    jmp .adv
.opt:
    mov qword [rbx + RxC.qmin], 0
    mov qword [rbx + RxC.qmax], 1
.adv:
    inc qword [rbx + RxC.pos]
.have:
    test r13d, r13d
    jnz .multi
    NODE rax, r12d
    cmp dword [rax + N_TYPE], NT_ASSERT
    je .nothing
    mov r13d, 1                         ; greedy?
    call peek
    cmp eax, '?'
    jne .greedy
    inc qword [rbx + RxC.pos]
    xor r13d, r13d
.greedy:
    mov edi, NT_REPEAT
    call new_node
    mov [rdx + N_A], r12d
    mov [rdx + N_GREEDY], r13d
    mov rcx, [rbx + RxC.qmin]
    mov [rdx + N_MIN], ecx
    mov rcx, [rbx + RxC.qmax]
    mov [rdx + N_MAX], ecx
    mov r12d, eax
    mov r13d, 1
    jmp .loop
.multi:
    lea rsi, [e_multi]
    mov rdx, r14
    jmp fail_at
.nothing:
    lea rsi, [e_nothing]
    mov rdx, r14
    jmp fail_at
.done:
    mov eax, r12d
    pop r14
    pop r13
    pop r12
    ret

; try_brace: pos is at '{'. A repeat {n} {n,} {,m} {n,m} {,} (as Python)?
;   yes: eax = 1, RxC.qmin / RxC.qmax set (-1: no limit), pos after the '}'
;   no:  eax = 0, nothing changed (the '{' is a plain character)
;   counts over 1000 and min > max are errors.
try_brace:
    mov rsi, [rbx + RxC.pat]
    mov rdi, [rbx + RxC.pos]
    mov r10, [rbx + RxC.patlen]
    inc rdi
    call .num
    mov r8, rax                         ; lo (-1: no digits)
    mov r9, rax
    xor r11d, r11d                      ; comma?
    cmp rdi, r10
    jae .no
    cmp byte [rsi + rdi], ','
    jne .close
    inc rdi
    mov r11d, 1
    call .num
    mov r9, rax                         ; hi (-1: none = no limit)
.close:
    cmp rdi, r10
    jae .no
    cmp byte [rsi + rdi], '}'
    jne .no
    test r11d, r11d
    jnz .valid
    cmp r8, -1
    je .no                              ; "{}"
.valid:
    cmp r8, -1
    jne .lo
    xor r8d, r8d
.lo:
    test r11d, r11d
    jnz .hi
    mov r9, r8
.hi:
    cmp r8, REGEX_MAX_REPEAT
    ja .big
    cmp r9, -1
    je .fine
    cmp r9, REGEX_MAX_REPEAT
    ja .big
    cmp r8, r9
    ja .minmax
.fine:
    inc rdi
    mov [rbx + RxC.pos], rdi
    mov [rbx + RxC.qmin], r8
    mov [rbx + RxC.qmax], r9
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret
.big:
    lea rsi, [e_count]
    jmp fail_here
.minmax:
    lea rsi, [e_minmax]
    jmp fail_here
.num:                                   ; digits at rdi -> rax (-1: none)
    mov rax, -1
.nl:
    cmp rdi, r10
    jae .nr
    movzx ecx, byte [rsi + rdi]
    sub ecx, '0'
    cmp ecx, 9
    ja .nr
    cmp rax, -1
    jne .acc
    xor eax, eax
.acc:
    imul rax, 10
    add rax, rcx
    cmp rax, 100000                     ; big enough to be an error
    jbe .nok
    mov eax, 100000
.nok:
    inc rdi
    jmp .nl
.nr:
    ret

; lit_node(edi = byte) -> eax = a CHAR node (letters in either case with
; REGEX_ICASE)
lit_node:
    push rdi
    mov edi, NT_CHAR
    call new_node
    pop rdi
    mov [rdx + N_A], edi
    test qword [rbx + RxC.flags], REGEX_ICASE
    jz .ret
    mov ecx, edi
    or ecx, 0x20
    sub ecx, 'a'
    cmp ecx, 25
    ja .ret
    add ecx, 'a'
    mov [rdx + N_A], ecx
    mov dword [rdx + N_B], 1
.ret:
    ret

; class_node(edi = class number) -> eax
class_node:
    push rdi
    mov edi, NT_CLASS
    call new_node
    pop rdi
    mov [rdx + N_A], edi
    ret

; assert_node(edi = kind) -> eax
assert_node:
    push rdi
    mov edi, NT_ASSERT
    call new_node
    pop rdi
    mov [rdx + N_A], edi
    ret

; one atom: a byte, . [ ] ( ) ^ $ or an escape
parse_atom:
    push r12
    push r13
    push r14
    call peek
    mov r12, [rbx + RxC.pos]
    cmp eax, '('
    je .group
    cmp eax, '['
    je .class
    cmp eax, '.'
    je .dot
    cmp eax, '^'
    je .caret
    cmp eax, '$'
    je .dollar
    cmp eax, '\'
    je .escape
    cmp eax, '*'
    je .nothing
    cmp eax, '+'
    je .nothing
    cmp eax, '?'
    je .nothing
    cmp eax, '{'
    je .brace
.lit:
    inc qword [rbx + RxC.pos]
    mov edi, eax
    call lit_node
    jmp .ret
.brace:
    call try_brace
    test eax, eax
    jnz .nothing
    mov eax, '{'
    jmp .lit
.nothing:
    lea rsi, [e_nothing]
    mov rdx, r12
    jmp fail_at
.dot:
    inc qword [rbx + RxC.pos]
    mov edi, C_DOT
    call class_node
    jmp .ret
.caret:
    inc qword [rbx + RxC.pos]
    mov edi, A_BOT
    test qword [rbx + RxC.flags], REGEX_MULTILINE
    jz .assert
    mov edi, A_BOL
    jmp .assert
.dollar:
    inc qword [rbx + RxC.pos]
    mov edi, A_EOTNL
    test qword [rbx + RxC.flags], REGEX_MULTILINE
    jz .assert
    mov edi, A_EOL
.assert:
    call assert_node
    jmp .ret
.class:
    call parse_class
    jmp .ret
.escape:
    call parse_escape
    jmp .ret
.group:
    inc qword [rbx + RxC.pos]
    mov r13d, -1                        ; group number (-1: (?: )
    call peek
    cmp eax, '?'
    jne .capture
    mov rax, [rbx + RxC.pos]
    inc rax
    cmp rax, [rbx + RxC.patlen]
    jae .badgroup
    mov rcx, [rbx + RxC.pat]
    cmp byte [rcx + rax], ':'
    jne .badgroup
    add qword [rbx + RxC.pos], 2
    jmp .inner
.capture:
    inc qword [rbx + RxC.ngroups]
    mov r13, [rbx + RxC.ngroups]
.inner:
    call parse_alt
    mov r14d, eax
    call peek
    cmp eax, ')'
    jne .missing
    inc qword [rbx + RxC.pos]
    mov eax, r14d
    cmp r13d, -1
    je .nocap
    mov edi, NT_GROUP
    call new_node
    mov [rdx + N_A], r14d
    mov [rdx + N_B], r13d
.ret:
    pop r14
    pop r13
    pop r12
    ret
.nocap:                                 ; (?:^) can be repeated (as in
    NODE rcx, eax                       ; Python), ^ alone cannot: a CAT
    cmp dword [rcx + N_TYPE], NT_ASSERT ; of one keeps it apart
    jne .ret
    mov edi, NT_CAT
    call new_node
    mov r13d, eax
    mov edi, eax
    mov esi, r14d
    call add_child
    mov eax, r13d
    jmp .ret
.missing:
    lea rsi, [e_paren]
    mov rdx, r12
    jmp fail_at
.badgroup:
    lea rsi, [e_group]
    mov rdx, r12
    jmp fail_at

; parse_escape: pos at '\' outside [ ] -> eax = node
parse_escape:
    mov rax, [rbx + RxC.pos]
    mov [rbx + RxC.epos], rax
    inc rax
    cmp rax, [rbx + RxC.patlen]
    jae .trailing
    mov rcx, [rbx + RxC.pat]
    movzx edi, byte [rcx + rax]
    inc rax
    mov [rbx + RxC.pos], rax
    lea rsi, [.classes]
    mov ecx, 6
.cls:                                   ; d D w W s S
    cmp dil, [rsi + rcx - 1]
    je .is_class
    dec ecx
    jnz .cls
    cmp edi, 'b'
    je .wordb
    cmp edi, 'B'
    je .nwordb
    cmp edi, 'A'
    je .bot
    cmp edi, 'Z'
    je .eot
    call byte_escape
    mov edi, eax
    jmp lit_node
.is_class:
    mov edi, ecx                        ; 1..6 = C_D .. C_NS
    jmp class_node
.wordb:
    mov edi, A_WORDB
    jmp assert_node
.nwordb:
    mov edi, A_NWORDB
    jmp assert_node
.bot:
    mov edi, A_BOT
    jmp assert_node
.eot:
    mov edi, A_EOT
    jmp assert_node
.trailing:
    lea rsi, [e_trailing]
    mov rdx, [rbx + RxC.epos]
    jmp fail_at
.classes: db "dDwWsS"

; byte_escape(edi = the character after '\', pos after it) -> eax = byte.
; \t \n \r \f \v \xHH, punctuation = itself; digits and other letters are
; errors (at RxC.epos).
byte_escape:
    mov eax, 9
    cmp edi, 't'
    je .ret
    mov eax, 10
    cmp edi, 'n'
    je .ret
    mov eax, 13
    cmp edi, 'r'
    je .ret
    mov eax, 12
    cmp edi, 'f'
    je .ret
    mov eax, 11
    cmp edi, 'v'
    je .ret
    cmp edi, 'x'
    je .hex
    mov eax, edi
    sub eax, '0'
    cmp eax, 9
    jbe .backref
    mov eax, edi
    or eax, 0x20
    sub eax, 'a'
    cmp eax, 25
    jbe .bad
    mov eax, edi
.ret:
    ret
.hex:
    call .digit
    shl eax, 4
    push rax
    call .digit
    pop rcx
    or eax, ecx
    ret
.digit:                                 ; the next pattern byte as a hex digit
    mov rcx, [rbx + RxC.pos]
    cmp rcx, [rbx + RxC.patlen]
    jae .badhex
    mov rax, [rbx + RxC.pat]
    movzx eax, byte [rax + rcx]
    inc qword [rbx + RxC.pos]
    sub eax, '0'
    cmp eax, 9
    jbe .dret
    add eax, '0'
    or eax, 0x20
    sub eax, 'a'
    cmp eax, 5
    ja .badhex
    add eax, 10
.dret:
    ret
.badhex:
    lea rsi, [e_hex]
    mov rdx, [rbx + RxC.epos]
    jmp fail_at
.backref:
    lea rsi, [e_backref]
    mov rdx, [rbx + RxC.epos]
    jmp fail_at
.bad:
    lea rsi, [e_escape]
    mov rdx, [rbx + RxC.epos]
    jmp fail_at

; parse_class: pos at '[' -> eax = CLASS node
parse_class:
    push r12
    push r13
    push r14
    push r15
    mov r12, [rbx + RxC.pos]             ; the '[' (for "missing ]")
    inc qword [rbx + RxC.pos]
    xor r13d, r13d                      ; negated?
    call peek
    cmp eax, '^'
    jne .not_neg
    mov r13d, 1
    inc qword [rbx + RxC.pos]
.not_neg:
    xor eax, eax
    mov [rbx + RxC.tmp], rax
    mov [rbx + RxC.tmp + 8], rax
    mov [rbx + RxC.tmp + 16], rax
    mov [rbx + RxC.tmp + 24], rax
    mov r14d, 1                         ; first item ( ']' there is a byte)
.loop:
    call peek
    cmp eax, -1
    je .missing
    cmp eax, ']'
    jne .item
    test r14d, r14d
    jz .close
.item:
    xor r14d, r14d
    mov rax, [rbx + RxC.pos]
    mov [rbx + RxC.rpos], rax
    call class_item
    mov r15d, eax                       ; low end, or -1 after \d etc.
    ; a range "x-y"? (a '-' before ']' is a byte)
    mov rcx, [rbx + RxC.pos]
    lea rdx, [rcx + 1]
    cmp rdx, [rbx + RxC.patlen]
    jae .single
    mov rsi, [rbx + RxC.pat]
    cmp byte [rsi + rcx], '-'
    jne .single
    cmp byte [rsi + rdx], ']'
    je .single
    cmp r15d, -1
    je .badrange
    mov [rbx + RxC.pos], rdx
    call class_item
    cmp eax, -1
    je .badrange
    cmp eax, r15d
    jb .badrange
    lea rdi, [rbx + RxC.tmp]
    mov esi, r15d
    mov edx, eax
    call set_range
    jmp .loop
.single:
    cmp r15d, -1
    je .loop
    bts [rbx + RxC.tmp], r15d
    jmp .loop
.close:
    inc qword [rbx + RxC.pos]
    test qword [rbx + RxC.flags], REGEX_ICASE
    jz .folded
    mov ecx, 'a'                        ; a letter in: both cases in
.fold:
    bt [rbx + RxC.tmp], ecx
    jc .both
    lea edx, [rcx - 32]
    bt [rbx + RxC.tmp], edx
    jnc .nextl
.both:
    bts [rbx + RxC.tmp], ecx
    lea edx, [rcx - 32]
    bts [rbx + RxC.tmp], edx
.nextl:
    inc ecx
    cmp ecx, 'z'
    jbe .fold
.folded:
    test r13d, r13d
    jz .stored
    lea rdi, [rbx + RxC.tmp]
    call invert_set
.stored:
    mov rax, [rbx + RxC.ncls]
    cmp rax, [rbx + RxC.clscap]
    jae .big
    inc qword [rbx + RxC.ncls]
    mov rdi, rax
    shl rdi, 5
    add rdi, [rbx + RxC.cls]
    mov rcx, [rbx + RxC.tmp]
    mov [rdi], rcx
    mov rcx, [rbx + RxC.tmp + 8]
    mov [rdi + 8], rcx
    mov rcx, [rbx + RxC.tmp + 16]
    mov [rdi + 16], rcx
    mov rcx, [rbx + RxC.tmp + 24]
    mov [rdi + 24], rcx
    mov edi, eax
    call class_node
    pop r15
    pop r14
    pop r13
    pop r12
    ret
.missing:
    lea rsi, [e_bracket]
    mov rdx, r12
    jmp fail_at
.badrange:
    lea rsi, [e_range]
    mov rdx, [rbx + RxC.rpos]
    jmp fail_at
.big:
    lea rsi, [e_big]
    jmp fail_here

; class_item: one byte or escape inside [ ] -> eax = byte, or -1 if it was
; a set (\d \w \s \D \W \S: added to RxC.tmp)
class_item:
    call peek
    cmp eax, '\'
    je .escape
    inc qword [rbx + RxC.pos]
    ret
.escape:
    mov rax, [rbx + RxC.pos]
    mov [rbx + RxC.epos], rax
    inc rax
    cmp rax, [rbx + RxC.patlen]
    jae .trailing
    mov rcx, [rbx + RxC.pat]
    movzx edi, byte [rcx + rax]
    inc rax
    mov [rbx + RxC.pos], rax
    lea rsi, [parse_escape.classes]
    mov ecx, 6
.cls:
    cmp dil, [rsi + rcx - 1]
    je .set
    dec ecx
    jnz .cls
    mov eax, 8
    cmp edi, 'b'                        ; \b in a class: backspace
    je .ret
    mov eax, edi
    sub eax, '0'
    cmp eax, 9
    jbe .bad
    jmp byte_escape
.set:
    shl ecx, 5
    add rcx, [rbx + RxC.cls]
    mov rax, [rcx]
    or [rbx + RxC.tmp], rax
    mov rax, [rcx + 8]
    or [rbx + RxC.tmp + 8], rax
    mov rax, [rcx + 16]
    or [rbx + RxC.tmp + 16], rax
    mov rax, [rcx + 24]
    or [rbx + RxC.tmp + 24], rax
    mov eax, -1
.ret:
    ret
.trailing:
    lea rsi, [e_trailing]
    mov rdx, [rbx + RxC.epos]
    jmp fail_at
.bad:
    lea rsi, [e_escape]
    mov rdx, [rbx + RxC.epos]
    jmp fail_at

; =============================================================================
;  The code generator (rbx = RxC)
; =============================================================================

; emit(edi = op, esi = x, edx = y) -> eax = the instruction's number
emit:
    mov rax, [rbx + RxC.ninst]
    cmp rax, [rbx + RxC.progcap]
    jb .room
    cmp rax, REGEX_MAX_INST
    jae .big
    push rdi
    push rsi
    push rdx
    mov rsi, [rbx + RxC.progcap]
    shl rsi, 1
    mov [rbx + RxC.progcap], rsi
    shl rsi, 4
    mov rdi, [rbx + RxC.prog]
    call nk_mem_realloc
    test rax, rax
    jz fail_nomem
    mov [rbx + RxC.prog], rax
    pop rdx
    pop rsi
    pop rdi
    mov rax, [rbx + RxC.ninst]
.room:
    mov rcx, rax
    shl rcx, 4
    add rcx, [rbx + RxC.prog]
    mov [rcx + I_OP], edi
    mov [rcx + I_X], esi
    mov [rcx + I_Y], edx
    mov dword [rcx + I_LINK], 0
    inc qword [rbx + RxC.ninst]
    ret
.big:
    lea rsi, [e_big]
    xor edx, edx
    jmp fail_at

; INST reg, number: reg = address of instruction number (32-bit reg)
%macro INST 2
    mov %1, %2
    shl %1, 4
    add %1, [rbx + RxC.prog]
%endmacro

; cnode(edi = node): emit its code
cnode:
    push r12
    push r13
    push r14
    push r15
    mov r12d, edi
    NODE rax, r12d
    mov ecx, [rax + N_TYPE]
    cmp ecx, NT_EMPTY
    je .ret
    cmp ecx, NT_CHAR
    je .char
    cmp ecx, NT_CLASS
    je .class
    cmp ecx, NT_ASSERT
    je .assert
    cmp ecx, NT_CAT
    je .cat
    cmp ecx, NT_ALT
    je .alt
    cmp ecx, NT_GROUP
    je .group
    jmp .rep_node
.char:
    mov edi, OP_CHAR
    cmp dword [rax + N_B], 0
    je .one
    mov edi, OP_CHARI
    jmp .one
.class:
    mov edi, OP_CLASS
    jmp .one
.assert:
    mov edi, OP_ASSERT
.one:
    mov esi, [rax + N_A]
    xor edx, edx
    call emit
    jmp .ret
.cat:
    mov r13d, [rax + N_A]
.cat_loop:
    cmp r13d, -1
    je .ret
    mov edi, r13d
    call cnode
    NODE rax, r13d
    mov r13d, [rax + N_NEXT]
    jmp .cat_loop
.alt:   ; SPLIT L1, L2; L1: a; JMP end; L2: SPLIT ... ; last; end:
    mov r13d, [rax + N_A]
    mov r14d, -1                        ; chain of the JMPs to patch
.alt_loop:
    NODE rax, r13d
    cmp dword [rax + N_NEXT], -1
    je .alt_last
    mov esi, dword [rbx + RxC.ninst]
    inc esi
    mov edi, OP_SPLIT
    xor edx, edx
    call emit
    mov r15d, eax
    mov edi, r13d
    call cnode
    mov edi, OP_JMP
    mov esi, r14d
    xor edx, edx
    call emit
    mov r14d, eax
    INST rax, r15
    mov ecx, dword [rbx + RxC.ninst]
    mov [rax + I_Y], ecx
    NODE rax, r13d
    mov r13d, [rax + N_NEXT]
    jmp .alt_loop
.alt_last:
    mov edi, r13d
    call cnode
    mov ecx, dword [rbx + RxC.ninst]
.alt_patch:
    cmp r14d, -1
    je .ret
    INST rax, r14
    mov r14d, [rax + I_X]
    mov [rax + I_X], ecx
    jmp .alt_patch
.group:
    mov r13d, [rax + N_B]
    mov r14d, [rax + N_A]
    lea esi, [r13d * 2]
    mov edi, OP_SAVE
    xor edx, edx
    call emit
    mov edi, r14d
    call cnode
    lea esi, [r13d * 2 + 1]
    mov edi, OP_SAVE
    xor edx, edx
    call emit
    jmp .ret
.rep_node:
    ; the copies that must be there: min (min - 1 for x{n,}, n >= 1)
    mov r13d, [rax + N_MIN]
    cmp dword [rax + N_MAX], -1
    jne .copies
    test r13d, r13d
    jz .copies
    dec r13d
.copies:
    test r13d, r13d
    jz .copies_done
    NODE rax, r12d
    mov edi, [rax + N_A]
    call cnode
    dec r13d
    jmp .copies
.copies_done:
    NODE rax, r12d
    mov edi, [rax + N_A]
    call node_nullable
    test eax, eax
    jnz .nul
    NODE rax, r12d
    cmp dword [rax + N_MAX], -1
    jne .bounded
    cmp dword [rax + N_MIN], 0
    jne .plus
    ; x*:  L: SPLIT L+1, out; x; JMP L; out:
    mov edi, OP_SPLIT
    xor esi, esi
    xor edx, edx
    call emit
    mov r14d, eax
    NODE rax, r12d
    mov edi, [rax + N_A]
    call cnode
    mov edi, OP_JMP
    mov esi, r14d
    xor edx, edx
    call emit
    mov r15d, dword [rbx + RxC.ninst]          ; out
    lea r13d, [r14d + 1]                ; the loop body
    INST rcx, r14
    jmp .set_split
.plus:
    ; x+:  L: x; SPLIT L, out; out:
    mov r14d, dword [rbx + RxC.ninst]
    mov edi, [rax + N_A]
    call cnode
    mov edi, OP_SPLIT
    xor esi, esi
    xor edx, edx
    call emit
    INST rcx, rax
    mov r13d, r14d                      ; back to the body
    lea r15d, [eax + 1]                 ; out
.set_split:                             ; rcx = SPLIT, r13d = body, r15d = out
    NODE rax, r12d
    cmp dword [rax + N_GREEDY], 0
    je .lazy
    mov [rcx + I_X], r13d
    mov [rcx + I_Y], r15d
    jmp .ret
.lazy:
    mov [rcx + I_X], r15d
    mov [rcx + I_Y], r13d
    jmp .ret
.bounded:
    ; x{n,m}: (m - n) times "SPLIT next, out; x"
    mov r13d, [rax + N_MAX]
    sub r13d, [rax + N_MIN]
    mov r14d, -1                        ; chain of the SPLITs to patch
.opt_loop:
    test r13d, r13d
    jz .opt_patch
    mov edi, OP_SPLIT
    xor esi, esi
    xor edx, edx
    call emit
    INST rcx, rax
    mov [rcx + I_LINK], r14d
    mov r14d, eax
    NODE rax, r12d
    mov edi, [rax + N_A]
    call cnode
    dec r13d
    jmp .opt_loop
.opt_patch:
    mov r15d, dword [rbx + RxC.ninst]          ; out
.opt_p:
    cmp r14d, -1
    je .ret
    INST rcx, r14
    lea r13d, [r14d + 1]
    mov r14d, [rcx + I_LINK]
    NODE rax, r12d
    cmp dword [rax + N_GREEDY], 0
    je .opt_lazy
    mov [rcx + I_X], r13d
    mov [rcx + I_Y], r15d
    jmp .opt_p
.opt_lazy:
    mov [rcx + I_X], r15d
    mov [rcx + I_Y], r13d
    jmp .opt_p

    ; The body can match the empty string. Python's rule: an optional
    ; iteration that took no byte is the last one (the loop goes on after
    ; it, not around again). So the body is there twice: B1 as compiled,
    ; and B0, a copy (copy_body) for the start of an optional iteration,
    ; whose byte tests go on in B1 and whose end leaves the loop. The
    ; program stays a plain NFA (no counters), so the VM and the DFA need
    ; no change.
.nul:
    NODE rax, r12d
    cmp dword [rax + N_MAX], -1
    jne .nul_bounded
    cmp dword [rax + N_MIN], 0
    jne .nul_plus
    ; x*:  L: SPLIT B0, out; B1: x; JMP L; B0: copy of B1; out:
    mov edi, OP_SPLIT
    xor esi, esi
    xor edx, edx
    call emit
    mov r14d, eax
    NODE rax, r12d
    mov edi, [rax + N_A]
    call cnode
    mov edi, OP_JMP
    mov esi, r14d
    xor edx, edx
    call emit
    lea edi, [r14d + 1]
    mov esi, eax
    mov edx, -1
    call copy_body
    mov r13d, eax                       ; an iteration starts in B0
    mov r15d, dword [rbx + RxC.ninst]          ; out
    INST rcx, r14
    jmp .set_split
.nul_plus:
    ; x+:  B1: x; L: SPLIT B0, out; B0: copy of B1; out:
    mov r14d, dword [rbx + RxC.ninst]
    mov edi, [rax + N_A]
    call cnode
    mov edi, OP_SPLIT
    xor esi, esi
    xor edx, edx
    call emit
    mov r15d, eax                       ; L
    mov edi, r14d
    mov esi, eax
    mov edx, -1
    call copy_body
    mov r13d, eax
    INST rcx, r15
    mov r15d, dword [rbx + RxC.ninst]          ; out
    jmp .set_split
.nul_bounded:
    ; x{n,m}: m - n optional copies. Each but the last:
    ;   S: SPLIT B0, out; B1: x; JMP next; B0: copy of B1; JMP out; next:
    ; the last one:  S: SPLIT B1, out; B1: x
    ; (the SPLIT's I_Y keeps where an iteration starts until the patching)
    mov r13d, [rax + N_MAX]
    sub r13d, [rax + N_MIN]
    mov r14d, -1                        ; chain of the SPLITs (I_LINK)
    mov r15d, -1                        ; chain of the JMPs to out (I_X)
.nb_loop:
    test r13d, r13d
    jz .nb_patch
    mov edi, OP_SPLIT
    xor esi, esi
    xor edx, edx
    call emit
    INST rcx, rax
    mov [rcx + I_LINK], r14d
    mov r14d, eax
    inc eax
    mov [rcx + I_Y], eax                ; B1
    NODE rax, r12d
    mov edi, [rax + N_A]
    call cnode
    cmp r13d, 1
    je .nb_next                         ; the last copy: B1 only
    mov edi, OP_JMP
    xor esi, esi
    xor edx, edx
    call emit
    push rax                            ; JMP next
    push rax
    lea edi, [r14d + 1]
    mov esi, eax
    mov edx, -1
    call copy_body
    INST rcx, r14
    mov [rcx + I_Y], eax                ; B0
    mov edi, OP_JMP
    mov esi, r15d
    xor edx, edx
    call emit
    mov r15d, eax
    pop rax
    pop rax
    INST rcx, rax
    mov edx, dword [rbx + RxC.ninst]
    mov [rcx + I_X], edx                ; next
.nb_next:
    dec r13d
    jmp .nb_loop
.nb_patch:
    mov edx, dword [rbx + RxC.ninst]           ; out
.nb_jmps:
    cmp r15d, -1
    je .nb_splits
    INST rcx, r15
    mov r15d, [rcx + I_X]
    mov [rcx + I_X], edx
    jmp .nb_jmps
.nb_splits:
    cmp r14d, -1
    je .ret
    INST rcx, r14
    mov r14d, [rcx + I_LINK]
    mov eax, [rcx + I_Y]                ; where an iteration starts
    NODE r8, r12d
    cmp dword [r8 + N_GREEDY], 0
    je .nb_lazy
    mov [rcx + I_X], eax
    mov [rcx + I_Y], edx
    jmp .nb_splits
.nb_lazy:
    mov [rcx + I_X], edx
    mov [rcx + I_Y], eax
    jmp .nb_splits
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; node_nullable(edi = node) -> eax = 1 if it can match the empty string.
; Clobbers rax, rcx, rdx.
node_nullable:
    push r12
    NODE r12, edi
    mov ecx, [r12 + N_TYPE]
    mov eax, 1
    cmp ecx, NT_EMPTY
    je .ret
    cmp ecx, NT_ASSERT
    je .ret
    xor eax, eax
    cmp ecx, NT_CHAR
    je .ret
    cmp ecx, NT_CLASS
    je .ret
    cmp ecx, NT_GROUP
    je .child
    cmp ecx, NT_REPEAT
    je .rep
    ; CAT: all children; ALT: any child
    mov edx, [r12 + N_A]
.list:
    cmp edx, -1
    je .end
    push rdx
    mov edi, edx
    call node_nullable
    pop rdx
    cmp dword [r12 + N_TYPE], NT_ALT
    je .alt
    test eax, eax
    jz .ret                             ; CAT: one that is not: no
    jmp .nextc
.alt:
    test eax, eax
    jnz .ret                            ; ALT: one that is: yes
.nextc:
    NODE rcx, edx
    mov edx, [rcx + N_NEXT]
    jmp .list
.end:
    xor eax, eax                        ; ALT: none; CAT: all (eax = 1 from
    cmp dword [r12 + N_TYPE], NT_CAT    ; the last), or empty
    sete al
    jmp .ret
.rep:
    mov eax, 1
    cmp dword [r12 + N_MIN], 0
    je .ret
.child:
    mov edi, [r12 + N_A]
    call node_nullable
.ret:
    pop r12
    ret

; copy_body(edi = start, esi = end, edx = exit) -> eax = the first
; instruction of a copy of start..end-1, appended to the program, for an
; iteration that has not taken a byte yet: after each byte test the copy
; jumps back into the original (to i + 1), a jump to end becomes a jump to
; exit (-1: to the instruction after the copy). Uses the I_LINK fields of
; start..end-1 (the new numbers).
copy_body:
    push r12
    push r13
    push r14
    push r15
    mov r15d, edi                       ; start
    mov r13d, esi                       ; end
    mov r14d, edx                       ; exit
    mov eax, dword [rbx + RxC.ninst]
    push rax                            ; the copy's first instruction
    push rax
    mov ecx, edi
.number:
    cmp ecx, r13d
    jae .numbered
    mov edx, ecx
    shl rdx, 4
    add rdx, [rbx + RxC.prog]
    mov [rdx + I_LINK], eax
    inc eax
    cmp dword [rdx + I_OP], OP_CLASS
    ja .nextn
    inc eax                             ; a byte test: and a JMP
.nextn:
    inc ecx
    jmp .number
.numbered:
    cmp r14d, -1
    jne .copy_start
    mov r14d, eax
.copy_start:
    mov r12d, r15d
.copy:
    cmp r12d, r13d
    jae .done
    mov ecx, r12d
    shl rcx, 4
    add rcx, [rbx + RxC.prog]
    mov edi, [rcx + I_OP]
    mov esi, [rcx + I_X]
    mov edx, [rcx + I_Y]
    cmp edi, OP_SPLIT
    je .split
    cmp edi, OP_JMP
    je .jmp
    call emit
    cmp edi, OP_CLASS
    ja .next
    mov edi, OP_JMP                     ; a byte taken: on in the original
    lea esi, [r12d + 1]
    xor edx, edx
    call emit
    jmp .next
.split:
    mov eax, edx
    call .map
    mov edx, eax
.jmp:
    mov eax, esi
    call .map
    mov esi, eax
    call emit
.next:
    inc r12d
    jmp .copy
.done:
    pop rax
    pop rax
    pop r15
    pop r14
    pop r13
    pop r12
    ret
; .map(eax = target) -> eax: its number in the copy
.map:
    cmp eax, r13d
    je .exit
    ja .same
    cmp eax, r15d
    jb .same
    shl rax, 4
    add rax, [rbx + RxC.prog]
    mov eax, [rax + I_LINK]
.same:
    ret
.exit:
    mov eax, r14d
    ret

; =============================================================================
;  The required text (rbx = RxC): the longest run of plain bytes that every
;  match contains. RxC.exact stays 1 if the whole pattern is that text.
; =============================================================================

; lit_walk(edi = node)
lit_walk:
    push r12
    push r13
    mov r12d, edi
    NODE rax, r12d
    mov ecx, [rax + N_TYPE]
    cmp ecx, NT_EMPTY
    je .ret
    cmp ecx, NT_CHAR
    je .char
    cmp ecx, NT_ASSERT
    je .assert
    cmp ecx, NT_CAT
    je .cat
    cmp ecx, NT_GROUP
    je .group
    cmp ecx, NT_REPEAT
    je .rep_node
.brk:                                 ; CLASS, ALT, ...: the run ends here
    call end_run
    mov qword [rbx + RxC.exact], 0
    jmp .ret
.char:
    mov edi, [rax + N_A]
    cmp edi, 10                         ; no '\n' (lines are searched alone)
    je .brk
    call lit_add
    jmp .ret
.assert:
    mov qword [rbx + RxC.exact], 0       ; zero width: the run goes on
    jmp .ret
.cat:
    mov r13d, [rax + N_A]
.cat_loop:
    cmp r13d, -1
    je .ret
    mov edi, r13d
    call lit_walk
    NODE rax, r13d
    mov r13d, [rax + N_NEXT]
    jmp .cat_loop
.group:
    mov edi, [rax + N_A]
    call lit_walk
    jmp .ret
.rep_node:
    mov edi, [rax + N_A]
    cmp dword [rax + N_MIN], 1
    jne .rep_char
    cmp dword [rax + N_MAX], 1
    jne .rep_char
    call lit_walk                       ; x{1}
    jmp .ret
.rep_char:
    NODE rcx, edi
    cmp dword [rcx + N_TYPE], NT_CHAR
    jne .brk
    cmp dword [rcx + N_A], 10
    je .brk
    mov r13d, [rax + N_MIN]
    test r13d, r13d
    jz .brk
.rep_loop:
    NODE rax, r12d
    NODE rcx, dword [rax + N_A]
    mov edi, [rcx + N_A]
    call lit_add
    dec r13d
    jnz .rep_loop
    NODE rax, r12d
    mov ecx, [rax + N_MAX]
    cmp ecx, [rax + N_MIN]
    jne .brk                          ; more may follow: the run ends
.ret:
    pop r13
    pop r12
    ret

; lit_add(edi = byte)
lit_add:
    mov rax, [rbx + RxC.runlen]
    cmp rax, LIT_MAX
    jae .full
    mov [rbx + RxC.run + rax], dil
    inc qword [rbx + RxC.runlen]
    ret
.full:
    mov qword [rbx + RxC.exact], 0
    ret

; end_run: keep the run if it is the longest so far; start a new one
end_run:
    mov rcx, [rbx + RxC.runlen]
    cmp rcx, [rbx + RxC.bestlen]
    jbe .done
    mov [rbx + RxC.bestlen], rcx
    lea rsi, [rbx + RxC.run]
    lea rdi, [rbx + RxC.best]
    rep movsb
.done:
    mov qword [rbx + RxC.runlen], 0
    ret

; analyze_first(rdi = Regex) -> rax = 1, or 0 if out of memory.
; Follows the program from instruction 0 without consuming anything:
; the bytes the reachable CHAR / CLASS instructions take are the bytes a
; match can start with; reaching MATCH means the pattern can match empty.
analyze_first:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, [rbx + Regex.ninst]
    lea rdi, [r12 * 8 + 16]             ; visited bytes (n) + stack (2n+1 dwords)
    add rdi, r12
    call nk_mem_alloc_zero
    test rax, rax
    jz .ret
    mov r13, rax                        ; visited[pc]
    lea r14, [rax + r12]                ; stack of pcs
    xor r15d, r15d                      ; its depth
    mov dword [r14], 0
    inc r15
.pop:
    test r15, r15
    jz .done
    dec r15
    mov esi, [r14 + r15 * 4]
.pc:
    cmp byte [r13 + rsi], 0
    jne .pop
    mov byte [r13 + rsi], 1
    mov rcx, rsi
    shl rcx, 4
    add rcx, [rbx + Regex.prog]
    mov eax, [rcx + I_OP]
    mov edx, [rcx + I_X]
    cmp eax, OP_CHAR
    je .char
    cmp eax, OP_CHARI
    je .chari
    cmp eax, OP_CLASS
    je .class
    cmp eax, OP_MATCH
    je .match
    cmp eax, OP_SPLIT
    je .split
    cmp eax, OP_JMP
    je .jmp
    inc esi                             ; SAVE, ASSERT: go on
    jmp .pc
.char:
    mov byte [rbx + Regex.first + rdx], 1
    jmp .pop
.chari:
    mov byte [rbx + Regex.first + rdx], 1
    mov byte [rbx + Regex.first + rdx - 32], 1
    jmp .pop
.class:
    shl rdx, 5
    add rdx, [rbx + Regex.cls]
    xor eax, eax
.cbit:
    bt [rdx], eax
    jnc .cnext
    mov byte [rbx + Regex.first + rax], 1
.cnext:
    inc eax
    cmp eax, 256
    jb .cbit
    jmp .pop
.match:
    mov qword [rbx + Regex.nullable], 1
    jmp .pop
.split:
    mov eax, [rcx + I_Y]
    mov [r14 + r15 * 4], eax
    inc r15
.jmp:
    mov esi, edx
    jmp .pc
.done:
    ; exactly one first byte: mem_chr can find it
    mov qword [rbx + Regex.firstbyte], -1
    xor eax, eax
    xor ecx, ecx                        ; how many
.count:
    cmp byte [rbx + Regex.first + rax], 0
    je .cn
    inc ecx
    mov rdx, rax
.cn:
    inc eax
    cmp eax, 256
    jb .count
    cmp ecx, 1
    jne .free
    mov [rbx + Regex.firstbyte], rdx
.free:
    mov rdi, r13
    call nk_mem_free
    mov eax, 1
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; make_bclasses(rdi = Regex): split the 256 bytes into classes that every
; instruction treats alike (refined by each CHAR, CHARI, CLASS, by the word
; bytes for \b and by '\n'). Sets .bclass, .nbclass, .wordb.
make_bclasses:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 32 + 2048 + 8              ; a set; the old -> new class map
    mov rbx, rdi
    lea rdi, [rbx + Regex.bclass]       ; all bytes in class 0
    xor eax, eax
    mov ecx, 32
    rep stosq
    mov qword [rbx + Regex.nbclass], 1
    ; the word bytes and '\n'
    mov rsi, [rbx + Regex.cls]
    add rsi, C_W * 32
    call .refine_by
    xor eax, eax
    mov [rsp], rax
    mov [rsp + 8], rax
    mov [rsp + 16], rax
    mov [rsp + 24], rax
    bts qword [rsp], 10
    mov rsi, rsp
    call .refine_by
    xor r12d, r12d                      ; instruction number
.inst:
    cmp r12, [rbx + Regex.ninst]
    jae .done
    mov rcx, r12
    shl rcx, 4
    add rcx, [rbx + Regex.prog]
    mov eax, [rcx + I_OP]
    mov edx, [rcx + I_X]
    cmp eax, OP_ASSERT
    jne .not_assert
    cmp edx, A_WORDB
    je .wb
    cmp edx, A_NWORDB
    jne .next
.wb:
    mov qword [rbx + Regex.wordb], 1
    jmp .next
.not_assert:
    cmp eax, OP_CLASS
    ja .next
    je .class
    xor r8d, r8d                        ; CHAR / CHARI: a set of 1 or 2
    mov [rsp], r8
    mov [rsp + 8], r8
    mov [rsp + 16], r8
    mov [rsp + 24], r8
    bts [rsp], edx
    cmp eax, OP_CHARI
    jne .single
    sub edx, 32
    bts [rsp], edx
.single:
    mov rsi, rsp
    call .refine_by
    jmp .next
.class:
    shl rdx, 5
    mov rsi, [rbx + Regex.cls]
    add rsi, rdx
    call .refine_by
.next:
    inc r12
    jmp .inst
.done:
    add rsp, 32 + 2048 + 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
; .refine_by(rsi = 256-bit set): each class splits into its bytes in the
; set and those not in it. (The map is at rsp + 8 + 32 here: one call deeper.)
.refine_by:
    lea rdi, [rsp + 8 + 32]
    mov r8, rdi
    mov eax, -1
    mov ecx, 512
    rep stosd                           ; map[old * 2 + in] = -1
    xor r13d, r13d                      ; classes so far
    xor ecx, ecx
.rb:
    movzx eax, byte [rbx + Regex.bclass + rcx]
    xor edx, edx
    bt [rsi], ecx
    adc edx, edx
    lea eax, [rax * 2 + rdx]
    mov edx, [r8 + rax * 4]
    cmp edx, -1
    jne .have
    mov edx, r13d
    mov [r8 + rax * 4], edx
    inc r13d
.have:
    mov [rbx + Regex.bclass + rcx], dl
    inc ecx
    cmp ecx, 256
    jb .rb
    mov [rbx + Regex.nbclass], r13
    ret

; =============================================================================
;  The Pike VM
; =============================================================================

; vm_call(rdi = Regex, rsi = buf, rdx = len, rcx = from,
;         r8 = mode | slots << 8, r9 = where to copy the slots, or 0)
;   -> rax = 1 matched, 0 not, -ENOMEM. With 0 slots, any match will do
;   (the first one found ends the search).
vm_call:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, Vm_size
    and rsp, -16
    mov rbx, rsp
    mov [rbx + Vm.h], rdi
    mov [rbx + Vm.buf], rsi
    mov [rbx + Vm.len], rdx
    mov [rbx + Vm.from], rcx
    movzx eax, r8b
    mov [rbx + Vm.mode], rax
    shr r8, 8
    mov [rbx + Vm.k], r8
    mov [rbx + Vm.out], r9
    mov rax, [rdi + Regex.prog]
    mov [rbx + Vm.prog], rax
    mov rax, [rdi + Regex.cls]
    mov [rbx + Vm.cls], rax
    mov rdx, [rdi + Regex.ninst]
    mov [rbx + Vm.n], rdx
    ; work area: 2 lists of n * (4 + 4 + 8k) bytes, a stack of 2n + 2
    ; entries of 16 bytes, 2 * k capture slots
    lea rax, [r8 + 1]
    imul rax, rdx
    shl rax, 4                          ; both lists
    mov rcx, rdx
    shl rcx, 5
    add rax, rcx                        ; the stack
    lea rcx, [r8 * 8 + 4]
    shl rcx, 1
    add rax, rcx                        ; the slots
    add rax, 64
    mov qword [rbx + Vm.heap], 0
    cmp rax, SCRATCH_STACK
    ja .heap
    sub rsp, rax
    and rsp, -16
    mov rsi, rsp
    jmp .lay
.heap:
    mov rdi, rax
    call nk_mem_alloc
    test rax, rax
    jz .nomem
    mov [rbx + Vm.heap], rax
    mov rsi, rax
.lay:
    mov rdx, [rbx + Vm.n]
    mov rcx, [rbx + Vm.k]
    imul rcx, rdx                       ; n * k
%macro VM_LIST 1
    mov [rbx + %1 + L_SPARSE], rsi
    lea rsi, [rsi + rdx * 4]
    mov [rbx + %1 + L_DENSE], rsi
    lea rsi, [rsi + rdx * 4]
    mov [rbx + %1 + L_CAPS], rsi
    lea rsi, [rsi + rcx * 8]
%endmacro
    VM_LIST Vm.l0
    VM_LIST Vm.l1
    mov [rbx + Vm.stack], rsi
    shl rdx, 5
    lea rsi, [rsi + rdx + 32]
    mov [rbx + Vm.cur], rsi
    mov rcx, [rbx + Vm.k]
    lea rsi, [rsi + rcx * 8]
    mov [rbx + Vm.mcaps], rsi
    call vm_run
    mov r12, rax
    test rax, rax
    jz .free
    mov rdi, [rbx + Vm.out]
    test rdi, rdi
    jz .free
    mov rsi, [rbx + Vm.mcaps]
    mov rcx, [rbx + Vm.k]
    rep movsq
.free:
    mov rdi, [rbx + Vm.heap]
    test rdi, rdi
    jz .ret
    call nk_mem_free
.ret:
    mov rax, r12
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.nomem:
    mov r12, -ENOMEM
    jmp .ret

; vm_run (rbx = Vm) -> rax = 1 if matched. Uses r12-r15 (vm_call keeps them).
;   r12 = text position, r13 = current list, r14 = next list, r15 = thread
vm_run:
    mov qword [rbx + Vm.matched], 0
    lea r13, [rbx + Vm.l0]
    lea r14, [rbx + Vm.l1]
    mov qword [r13 + L_CNT], 0
    mov r12, [rbx + Vm.from]
.step:
    cmp qword [rbx + Vm.matched], 0
    jne .noadd                          ; found: no later starts
    mov rdi, [rbx + Vm.h]
    test byte [rbx + Vm.mode], MODE_FULL
    jnz .fixed
    cmp qword [rdi + Regex.anchored], 0
    jne .anch
    cmp qword [r13 + L_CNT], 0
    jne .add
    cmp qword [rdi + Regex.nullable], 0
    jne .add
    call skip                           ; nothing running: jump ahead
    test eax, eax
    jz .end
    jmp .add
.anch:
    test r12, r12
    jnz .noadd
    jmp .add
.fixed:
    cmp r12, [rbx + Vm.from]
    jne .noadd
.add:                                   ; a new thread, last in priority
    mov rcx, [rbx + Vm.k]
    mov rdi, [rbx + Vm.cur]
    mov rax, -1
    rep stosq
    mov rdi, r13
    xor esi, esi
    mov rdx, r12
    call add_thread
.noadd:
    cmp qword [r13 + L_CNT], 0
    je .end
    mov qword [r14 + L_CNT], 0
    xor r15d, r15d
.thr:
    cmp r15, [r13 + L_CNT]
    jae .swap
    mov rax, [r13 + L_DENSE]
    mov esi, [rax + r15 * 4]
    mov rcx, rsi
    shl rcx, 4
    add rcx, [rbx + Vm.prog]
    mov eax, [rcx + I_OP]
    cmp eax, OP_MATCH
    ja .next                            ; SPLIT, JMP ...: not a thread
    je .match
    cmp r12, [rbx + Vm.len]
    jae .next
    mov rdx, [rbx + Vm.buf]
    movzx edx, byte [rdx + r12]
    mov edi, [rcx + I_X]
    cmp eax, OP_CHARI
    je .chari
    ja .class
    cmp edx, edi
    jne .next
    jmp .take
.chari:
    or edx, 0x20
    cmp edx, edi
    jne .next
    jmp .take
.class:
    shl rdi, 5
    add rdi, [rbx + Vm.cls]
    bt [rdi], edx
    jnc .next
.take:                                  ; the thread goes on at r12 + 1
    mov rcx, [rbx + Vm.k]
    test rcx, rcx
    jz .take2
    mov rax, r15
    imul rax, rcx
    mov rsi, [r13 + L_CAPS]
    lea rsi, [rsi + rax * 8]
    mov rdi, [rbx + Vm.cur]
    rep movsq
.take2:
    mov rax, [r13 + L_DENSE]
    mov esi, [rax + r15 * 4]
    inc esi
    mov rdi, r14
    lea rdx, [r12 + 1]
    call add_thread
.next:
    inc r15
    jmp .thr
.match:
    test byte [rbx + Vm.mode], MODE_FULL
    jz .accept
    cmp r12, [rbx + Vm.len]
    jne .next
.accept:
    mov qword [rbx + Vm.matched], 1
    mov rcx, [rbx + Vm.k]
    test rcx, rcx
    jz .end                             ; yes/no only: done
    mov rax, r15
    imul rax, rcx
    mov rsi, [r13 + L_CAPS]
    lea rsi, [rsi + rax * 8]
    mov rdi, [rbx + Vm.mcaps]
    rep movsq
    ; the threads after this one have lower priority: dropped
.swap:
    xchg r13, r14
    cmp r12, [rbx + Vm.len]
    jae .end
    inc r12
    jmp .step
.end:
    mov rax, [rbx + Vm.matched]
    ret

; skip: no thread runs; move r12 to the next byte a match can start with.
;   eax = 0 if there is none (then no match can start any more)
skip:
    mov rdi, [rbx + Vm.h]
    mov rsi, [rbx + Vm.buf]
    mov rdx, [rbx + Vm.len]
    mov rax, [rdi + Regex.firstbyte]
    cmp rax, -1
    je .table
    lea rdi, [rsi + r12]
    sub rdx, r12
    mov rsi, rdx
    mov rdx, rax
    call nk_mem_chr
    test rax, rax
    jz .none
    sub rax, [rbx + Vm.buf]
    mov r12, rax
    mov eax, 1
    ret
.table:
    lea rcx, [rdi + Regex.first]
.tl:
    cmp r12, rdx
    jae .none
    movzx eax, byte [rsi + r12]
    cmp byte [rcx + rax], 0
    jne .found
    inc r12
    jmp .tl
.found:
    mov eax, 1
    ret
.none:
    xor eax, eax
    ret

; add_thread(rdi = list, esi = pc, rdx = text position): add pc and all
; it leads to without consuming a byte, in priority order, with the
; captures in Vm.cur (restored before returning). An instruction already
; in the list is not added again (a higher-priority thread got there).
; Keeps rbx, rdx, rdi, r12-r15.
add_thread:
    push r12
    push r13
    mov r8, [rbx + Vm.stack]
    xor r9d, r9d                        ; stack depth
    mov r10, [rdi + L_SPARSE]
    mov r11, [rdi + L_DENSE]
.pc:
    mov eax, [r10 + rsi * 4]            ; in the list already?
    cmp rax, [rdi + L_CNT]
    jae .new
    cmp [r11 + rax * 4], esi
    je .pop
.new:
    mov rax, [rdi + L_CNT]
    mov [r10 + rsi * 4], eax
    mov [r11 + rax * 4], esi
    inc qword [rdi + L_CNT]
    mov rcx, rsi
    shl rcx, 4
    add rcx, [rbx + Vm.prog]
    mov r12d, [rcx + I_OP]
    cmp r12d, OP_MATCH
    jbe .keep
    cmp r12d, OP_JMP
    je .jmp
    jb .split
    cmp r12d, OP_SAVE
    je .save
    mov ecx, [rcx + I_X]                ; ASSERT
    call check_assert
    test eax, eax
    jz .pop
    inc esi
    jmp .pc
.jmp:
    mov esi, [rcx + I_X]
    jmp .pc
.split:                                 ; x now, y later
    mov eax, [rcx + I_Y]
    mov r12, r9
    shl r12, 4
    mov [r8 + r12], rax
    inc r9
    mov esi, [rcx + I_X]
    jmp .pc
.save:
    mov r12d, [rcx + I_X]
    cmp r12, [rbx + Vm.k]
    jae .save_skip                      ; a slot this search does not keep
    mov r13, [rbx + Vm.cur]
    mov rax, r9
    shl rax, 4
    mov rcx, [r13 + r12 * 8]
    mov [r8 + rax + 8], rcx             ; restore it later
    mov [r13 + r12 * 8], rdx
    bts r12, 63
    mov [r8 + rax], r12
    inc r9
.save_skip:
    inc esi
    jmp .pc
.keep:                                  ; a byte test or MATCH: a thread
    mov rcx, [rbx + Vm.k]
    test rcx, rcx
    jz .pop
    mov rax, [rdi + L_CNT]
    dec rax
    imul rax, rcx
    shl rax, 3
    add rax, [rdi + L_CAPS]
    mov r12, [rbx + Vm.cur]
.cp:
    mov r13, [r12 + rcx * 8 - 8]
    mov [rax + rcx * 8 - 8], r13
    dec rcx
    jnz .cp
.pop:
    test r9, r9
    jz .done
    dec r9
    mov rax, r9
    shl rax, 4
    mov rsi, [r8 + rax]
    btr rsi, 63
    jnc .pc                             ; explore a pc
    mov rcx, [r8 + rax + 8]             ; restore a slot
    mov r12, [rbx + Vm.cur]
    mov [r12 + rsi * 8], rcx
    jmp .pop
.done:
    pop r13
    pop r12
    ret

; check_assert(ecx = kind, rdx = position) -> eax = 1 if it holds.
; Clobbers rax, rcx, r12, r13.
check_assert:
    mov r12, [rbx + Vm.buf]
    mov r13, [rbx + Vm.len]
    cmp ecx, A_EOTNL
    je .eotnl
    cmp ecx, A_EOT
    jb .bot
    je .eot
    cmp ecx, A_EOL
    jb .bol
    je .eol
    push rcx
    mov rcx, [rbx + Vm.cls]
    add rcx, C_W * 32
    xor eax, eax                        ; a word byte before?
    test rdx, rdx
    jz .before
    movzx eax, byte [r12 + rdx - 1]
    bt [rcx], eax
    setc al
    movzx eax, al
.before:
    cmp rdx, r13                        ; and after?
    jae .after0
    movzx r13d, byte [r12 + rdx]
    bt [rcx], r13d
    setc r13b
    movzx r13d, r13b
    jmp .after
.after0:
    xor r13d, r13d
.after:
    xor eax, r13d                       ; 1: a boundary
    pop rcx
    cmp ecx, A_WORDB
    je .ret
    xor eax, 1
.ret:
    ret
.bot:
    xor eax, eax
    test rdx, rdx
    sete al
    ret
.eot:
    xor eax, eax
    cmp rdx, r13
    sete al
    ret
.bol:
    mov eax, 1
    test rdx, rdx
    jz .ret
    cmp byte [r12 + rdx - 1], 10
    sete al
    ret
.eol:
    mov eax, 1
    cmp rdx, r13
    je .ret
    cmp byte [r12 + rdx], 10
    sete al
    ret
.eotnl:                                 ; the end, or a '\n' that is the last byte
    mov eax, 1
    cmp rdx, r13
    je .ret
    xor eax, eax
    lea rcx, [rdx + 1]
    cmp rcx, r13
    jne .ret
    cmp byte [r12 + rdx], 10
    sete al
    ret

; =============================================================================
;  The public routines
; =============================================================================

; lit_find(rdi = Regex, rsi = ptr, rdx = len) -> rax = the required text's
; first place in ptr[0..len), or 0
lit_find:
    mov rcx, [rdi + Regex.litlen]
    test qword [rdi + Regex.flags], REGEX_ICASE
    lea rax, [rdi + Regex.lit]
    mov rdi, rsi
    mov rsi, rdx
    mov rdx, rax
    jnz .nocase
    jmp nk_mem_find
.nocase:
    jmp nk_mem_find_nocase

; nk_regex_search(re, buf, len) / nk_regex_search_from(re, buf, len, from)
nk_regex_search:
    xor ecx, ecx
nk_regex_search_from:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 24
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    cmp r14, r13
    ja .no
    cmp qword [rbx + Regex.litlen], 0
    je .vm
    mov rdi, rbx                        ; not even the required text: no
    lea rsi, [r12 + r14]
    mov rdx, r13
    sub rdx, r14
    call lit_find
    test rax, rax
    jz .no
    cmp qword [rbx + Regex.exact], 0
    je .vm
    sub rax, r12                        ; just that text: found it
    mov rdx, rax
    mov rcx, rax
    add rcx, [rbx + Regex.litlen]
    mov eax, 1
    jmp .ret
.vm:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    mov r8d, 2 << 8
    mov r9, rsp
    call vm_call
    test rax, rax
    jle .ret
    mov rdx, [rsp]
    mov rcx, [rsp + 8]
    jmp .ret
.no:
    xor eax, eax
.ret:
    add rsp, 24
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; nk_regex_exec(re, buf, len, from, caps)
nk_regex_exec:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov r15, r8
    cmp r14, r13
    ja .no
    cmp qword [rbx + Regex.litlen], 0
    je .vm
    mov rdi, rbx
    lea rsi, [r12 + r14]
    mov rdx, r13
    sub rdx, r14
    call lit_find
    test rax, rax
    jz .no
.vm:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    mov r8, [rbx + Regex.ngroups]
    lea r8, [r8 * 2 + 2]
    shl r8, 8
    mov r9, r15
    call vm_call
    test rax, rax
    jle .ret
    mov rdx, [r15]
    mov rcx, [r15 + 8]
    jmp .ret
.no:
    xor eax, eax
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; nk_regex_match(re, cstr): the whole string
nk_regex_match:
    push rbx
    push r12
    sub rsp, 8
    mov rbx, rdi
    mov r12, rsi
    mov rdi, rsi
    call nk_strlen
    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    xor ecx, ecx
    mov r8d, MODE_FULL
    xor r9d, r9d
    call vm_call
    add rsp, 8
    pop r12
    pop rbx
    ret

; nk_regex_find_line(re, buf, len) -> rax 1/0, rdx line start, rcx end
;   r12 = buf, r13 = len, r14 = where to go on, r15 = line start,
;   rbx = the DFA (when the program is small enough), [rbp - 56] = line end,
;   [rbp - 64] = how often the DFA's area was full
nk_regex_find_line:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov [rbp - 48], rdi                 ; the regex
    mov r12, rsi
    mov r13, rdx
    xor r14d, r14d
    xor ebx, ebx
    mov [rbp - 64], rbx                 ; times the DFA area was full
    cmp qword [rdi + Regex.exact], 0
    jne .line
    cmp qword [rdi + Regex.nbclass], 0
    je .line
    cmp qword [nk_regex_use_dfa], 0
    je .line
    ; the DFA's memory, on the stack
    mov rax, [rdi + Regex.ninst]
    imul rax, 40
    add rax, Dfa_size + DFA_HASH * 4 + DFA_AREA + 128
    sub rsp, rax
    and rsp, -16
    mov rbx, rsp
    call dfa_init
.line:
    cmp r14, r13
    jae .no
    mov rdi, [rbp - 48]
    cmp qword [rdi + Regex.litlen], 0
    je .plain
    ; the next place of the required text, and the line around it
    lea rsi, [r12 + r14]
    mov rdx, r13
    sub rdx, r14
    call lit_find
    test rax, rax
    jz .no
    mov [rbp - 56], rax                 ; (its address for now)
    lea rdi, [r12 + r14]
    mov rsi, rax
    sub rsi, rdi
    mov edx, 10
    call nk_mem_rchr
    mov r15, r14
    test rax, rax
    jz .start_known
    lea r15, [rax + 1]
    sub r15, r12
.start_known:
    mov rdi, [rbp - 56]                 ; the line's end from there
    jmp .find_end
.plain:
    mov r15, r14
    lea rdi, [r12 + r14]
.find_end:
    mov rsi, r12
    add rsi, r13
    sub rsi, rdi
    mov edx, 10
    call nk_mem_chr
    mov rcx, r13
    test rax, rax
    jz .end_known
    mov rcx, rax
    sub rcx, r12
.end_known:
    mov [rbp - 56], rcx
    mov rdi, [rbp - 48]
    cmp qword [rdi + Regex.exact], 0
    jne .yes
    test rbx, rbx
    jz .vm
    lea rsi, [r12 + r15]
    mov rdx, rcx
    sub rdx, r15
    call dfa_line
    test rax, rax
    jns .tested
    call dfa_reset                      ; too many states: start over,
    inc qword [rbp - 64]                ; and after 4 times, no more DFA
    cmp qword [rbp - 64], 4
    jb .vm
    xor ebx, ebx
.vm:                                    ; the VM does this line
    mov rdi, [rbp - 48]
    lea rsi, [r12 + r15]
    mov rdx, [rbp - 56]
    sub rdx, r15
    xor ecx, ecx
    xor r8d, r8d                        ; 0 slots: any match will do
    xor r9d, r9d
    call vm_call
    test rax, rax
    js .ret
.tested:
    jnz .yes
    mov r14, [rbp - 56]
    inc r14
    jmp .line
.yes:
    mov eax, 1
    mov rdx, r15
    mov rcx, [rbp - 56]
    jmp .ret
.no:
    xor eax, eax
.ret:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; =============================================================================
;  The lazy DFA (for regex_find_line: yes or no for one line)
; =============================================================================
;  A DFA state is a set of program counters (the threads waiting for the
;  next byte; a bit set) plus what the byte before was (line start, word
;  byte, other: enough for ^ $ \b \B). Its row says, for each byte class,
;  which state comes next, or that a match ended before that byte. States
;  and rows are made the first time they are needed, by running the VM's
;  add_thread on the set; after that, a line costs one table step per
;  byte. If the 64 KiB area is full, the line is done by the VM and the
;  DFA starts again empty.

struc Dfa
  .vm:       resb Vm_size   ; first: rbx is also the Vm for add_thread
  .bcl:      resq 1         ; the Regex's byte -> class table
  .nb:       resq 1         ; byte classes
  .bw:       resq 1         ; bytes in a state's bit set
  .keyoff:   resq 1         ; where the bit set is in a state
  .ssize:    resq 1         ; bytes per state
  .area:     resq 1
  .free:     resq 1         ; next free offset in the area
  .hash:     resq 1         ; DFA_HASH dwords: state offsets (0: none)
  .start:    resq 1         ; offset of the start state (0: not made yet)
  .floating: resq 1         ; a match may start anywhere (not anchored)
  .wordb:    resq 1
  .c:        resq 1         ; the byte being stepped over
  .pos:      resq 1         ; the position in .ctx
  .ctx:      resb 16        ; the bytes around it, for check_assert
  .key:      resb 64        ; the next state's bit set (programs <= 512)
endstruc
; a state: next in its hash chain, end-of-line answer (0 not known, 1 no,
; 2 yes), what came before (0 line start, 1 word byte, 2 other), its row of
; nb dwords (0: not known, 1: a match, else the next state's offset), then
; its bit set
%define S_NEXT  0
%define S_EOL   4
%define S_CTX   8
%define S_ROW   16

; dfa_init(rdi = Regex), rbx = the area (Dfa, then the work memory)
dfa_init:
    mov [rbx + Vm.h], rdi
    mov rax, [rdi + Regex.prog]
    mov [rbx + Vm.prog], rax
    mov rax, [rdi + Regex.cls]
    mov [rbx + Vm.cls], rax
    xor eax, eax
    mov [rbx + Vm.k], rax
    mov [rbx + Vm.mode], rax
    mov rdx, [rdi + Regex.ninst]
    mov [rbx + Vm.n], rdx
    lea rsi, [rbx + Dfa_size]
    mov [rbx + Vm.l0 + L_SPARSE], rsi
    lea rsi, [rsi + rdx * 4]
    mov [rbx + Vm.l0 + L_DENSE], rsi
    lea rsi, [rsi + rdx * 4 + 15]
    and rsi, -16
    mov [rbx + Vm.stack], rsi
    mov rax, rdx
    shl rax, 5
    lea rsi, [rsi + rax + 32]
    mov [rbx + Dfa.hash], rsi
    add rsi, DFA_HASH * 4
    mov [rbx + Dfa.area], rsi
    lea rax, [rdi + Regex.bclass]
    mov [rbx + Dfa.bcl], rax
    mov rax, [rdi + Regex.nbclass]
    mov [rbx + Dfa.nb], rax
    lea rax, [rax * 4 + 16 + 7]
    and rax, -8
    mov [rbx + Dfa.keyoff], rax
    lea rcx, [rdx + 63]
    shr rcx, 6
    shl rcx, 3
    mov [rbx + Dfa.bw], rcx
    lea rax, [rax + rcx + 15]
    and rax, -16
    mov [rbx + Dfa.ssize], rax
    mov rax, [rdi + Regex.anchored]
    xor eax, 1
    mov [rbx + Dfa.floating], rax
    mov rax, [rdi + Regex.wordb]
    mov [rbx + Dfa.wordb], rax
    ; fall through
; dfa_reset: no states
dfa_reset:
    mov qword [rbx + Dfa.free], 16
    mov qword [rbx + Dfa.start], 0
    mov rdi, [rbx + Dfa.hash]
    xor eax, eax
    mov ecx, DFA_HASH / 2
    rep stosq
    ret

; dfa_line(rsi = line, rdx = its length) -> rax = 1 match, 0 no, -1 the
; area is full. r12 = position, r13 = end, r14 = state, r15 = area
dfa_line:
    push r12
    push r13
    push r14
    push r15
    mov r12, rsi
    lea r13, [rsi + rdx]
    mov r15, [rbx + Dfa.area]
    mov rax, [rbx + Dfa.start]
    test rax, rax
    jnz .have_start
    lea rdi, [rbx + Dfa.key]            ; the start state: {0}, line start
    xor eax, eax
    mov ecx, 8
    rep stosq
    bts qword [rbx + Dfa.key], 0
    xor esi, esi
    call dfa_find
    test rax, rax
    jz .full
    mov [rbx + Dfa.start], rax
.have_start:
    lea r14, [r15 + rax]
    mov r8, [rbx + Dfa.bcl]
.loop:
    cmp r12, r13
    jae .end
    movzx edi, byte [r12]
    movzx eax, byte [r8 + rdi]
    mov eax, [r14 + S_ROW + rax * 4]
    cmp eax, 1
    jbe .slow
.go:
    lea r14, [r15 + rax]
    inc r12
    jmp .loop
.slow:
    je .match
    call dfa_step
    mov r8, [rbx + Dfa.bcl]
    cmp eax, 1
    ja .go
    je .match
.full:
    mov rax, -1
    jmp .ret
.match:
    mov eax, 1
    jmp .ret
.end:
    mov eax, [r14 + S_EOL]
    test eax, eax
    jnz .known
    call dfa_eol
.known:
    sub eax, 1                          ; 2 -> 1, 1 -> 0
.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; dfa_ctx(edi = the next byte, or -1 at the end of the line): set Vm.buf,
; Vm.len and Dfa.pos for check_assert from state r14's "before"
dfa_ctx:
    lea rax, [rbx + Dfa.ctx]
    mov [rbx + Vm.buf], rax
    mov ecx, [r14 + S_CTX]
    xor edx, edx                        ; position
    test ecx, ecx
    jz .at
    mov edx, 'a'
    cmp ecx, 1
    je .before
    mov edx, ' '
.before:
    mov [rax], dl
    inc rax
    mov edx, 1
.at:
    mov [rbx + Dfa.pos], rdx
    mov [rax], dil
    lea rcx, [rdx + 1]                  ; a next byte: len = pos + 1
    cmp edi, -1
    jne .len
    mov rcx, rdx                        ; the end: len = pos
.len:
    mov [rbx + Vm.len], rcx
    ret

; dfa_closure: Vm.l0 = everything state r14's set leads to at Dfa.pos
dfa_closure:
    push r12
    push r13
    mov qword [rbx + Vm.l0 + L_CNT], 0
    xor r12d, r12d                      ; qword number in the set
.q:
    cmp r12, [rbx + Dfa.bw]
    jae .done
    mov rax, [rbx + Dfa.keyoff]
    add rax, r14
    mov r13, [rax + r12]
.bit:
    test r13, r13
    jz .nextq
    bsf rsi, r13
    lea rax, [r13 - 1]
    and r13, rax
    lea rsi, [rsi + r12 * 8]
    lea rdi, [rbx + Vm.l0]
    mov rdx, [rbx + Dfa.pos]
    call add_thread
    jmp .bit
.nextq:
    add r12, 8
    jmp .q
.done:
    pop r13
    pop r12
    ret

; dfa_step(edi = byte) -> eax = the next state's offset, 1 = a match ends
; before this byte, 0 = the area is full. Fills in the row of state r14.
dfa_step:
    push r12
    push r13
    mov [rbx + Dfa.c], rdi
    call dfa_ctx
    call dfa_closure
    ; the new set: pc + 1 of each thread that takes the byte
    lea rdi, [rbx + Dfa.key]
    xor eax, eax
    mov ecx, 8
    rep stosq
    xor r12d, r12d
    mov r8, [rbx + Vm.l0 + L_DENSE]
    mov r9, [rbx + Vm.prog]
    mov edx, dword [rbx + Dfa.c]
.t:
    cmp r12, [rbx + Vm.l0 + L_CNT]
    jae .made
    mov esi, [r8 + r12 * 4]
    mov rcx, rsi
    shl rcx, 4
    add rcx, r9
    mov eax, [rcx + I_OP]
    mov edi, [rcx + I_X]
    cmp eax, OP_MATCH
    je .match
    ja .nt
    cmp eax, OP_CHARI
    je .chari
    ja .class
    cmp edx, edi
    jne .nt
    jmp .take
.chari:
    mov eax, edx
    or eax, 0x20
    cmp eax, edi
    jne .nt
    jmp .take
.class:
    shl rdi, 5
    add rdi, [rbx + Vm.cls]
    bt [rdi], edx
    jnc .nt
.take:
    inc esi
    bts [rbx + Dfa.key], esi
.nt:
    inc r12
    jmp .t
.match:
    mov eax, 1
    jmp .store
.made:
    cmp qword [rbx + Dfa.floating], 0
    je .ctx
    bts qword [rbx + Dfa.key], 0
.ctx:
    mov esi, 2                          ; before the next state: other
    cmp qword [rbx + Dfa.wordb], 0
    je .find
    mov rcx, [rbx + Vm.cls]
    bt [rcx + C_W * 32], edx
    jnc .find
    mov esi, 1                          ; a word byte
.find:
    call dfa_find
    test eax, eax
    jz .ret
.store:
    mov rdx, [rbx + Dfa.c]
    mov rcx, [rbx + Dfa.bcl]
    movzx edx, byte [rcx + rdx]
    mov [r14 + S_ROW + rdx * 4], eax
.ret:
    pop r13
    pop r12
    ret

; dfa_eol -> eax = 2 if a match ends at the end of the line, else 1
; (kept in state r14)
dfa_eol:
    mov edi, -1
    call dfa_ctx
    call dfa_closure
    mov r8, [rbx + Vm.l0 + L_DENSE]
    mov r9, [rbx + Vm.prog]
    xor ecx, ecx
    mov eax, 1
.t:
    cmp rcx, [rbx + Vm.l0 + L_CNT]
    jae .done
    mov esi, [r8 + rcx * 4]
    shl rsi, 4
    inc rcx
    cmp dword [r9 + rsi + I_OP], OP_MATCH
    jne .t
    mov eax, 2
.done:
    mov [r14 + S_EOL], eax
    ret

; dfa_find(esi = before) -> rax = offset of the state (Dfa.key, esi),
; made if new; 0 if the area is full
dfa_find:
    mov r8, [rbx + Dfa.bw]
    lea r9, [rbx + Dfa.key]
    mov rax, 0x9E3779B97F4A7C15
    mov r10, rax
    imul rax, rsi
    xor ecx, ecx
.h:
    xor rax, [r9 + rcx]
    imul rax, r10
    add rcx, 8
    cmp rcx, r8
    jb .h
    shr rax, 40
    and eax, DFA_HASH - 1
    mov r11, [rbx + Dfa.hash]
    lea r11, [r11 + rax * 4]            ; the bucket
    mov r10, [rbx + Dfa.area]
    mov eax, [r11]
.chain:
    test eax, eax
    jz .new
    lea rdi, [r10 + rax]
    cmp [rdi + S_CTX], esi
    jne .next
    add rdi, [rbx + Dfa.keyoff]
    xor ecx, ecx
.cmp:
    mov rdx, [rdi + rcx]
    cmp rdx, [r9 + rcx]
    jne .next
    add rcx, 8
    cmp rcx, r8
    jb .cmp
    ret                                 ; found: rax = its offset
.next:
    mov eax, [r10 + rax + S_NEXT]
    jmp .chain
.new:
    mov rax, [rbx + Dfa.free]
    mov rcx, rax
    add rcx, [rbx + Dfa.ssize]
    cmp rcx, DFA_AREA
    ja .full
    mov [rbx + Dfa.free], rcx
    lea rdi, [r10 + rax]
    mov rdx, rdi
    mov rcx, [rbx + Dfa.keyoff]         ; header and row: 0
    shr rcx, 3
    push rax
    xor eax, eax
    rep stosq
    mov [rdx + S_CTX], esi
    mov rsi, r9                         ; then the set
    mov rcx, r8
    shr rcx, 3
    rep movsq
    pop rax
    mov ecx, [r11]
    mov [rdx + S_NEXT], ecx
    mov [r11], eax
    ret
.full:
    xor eax, eax
    ret

nk_regex_groups:
    mov rax, [rdi + Regex.ngroups]
    ret

nk_regex_literal:
    mov rdx, [rdi + Regex.litlen]
    mov rcx, [rdi + Regex.exact]
    lea rax, [rdi + Regex.lit]
    test rdx, rdx
    jnz .ret
    xor eax, eax
.ret:
    ret

nk_regex_free:
    test rdi, rdi
    jz .ret
    jmp nk_mem_free
.ret:
    ret
