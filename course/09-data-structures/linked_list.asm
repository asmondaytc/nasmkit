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
