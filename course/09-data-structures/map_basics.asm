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
