; must NOT assemble: a bare label in ccallf's double list would pass an address
%include "ccall.inc"
extern printf
section .data
price: dq 1.5
fmt: db "%f", 10, 0
section .text
global main
main:
    ccallf printf, {fmt}, {price}
    ret
