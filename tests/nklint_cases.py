#!/usr/bin/env python3
"""tests/nklint_cases.py - small programs that tools/nklint must flag (and
ones it must leave alone). Each case: the body of _start or of a proc, and
the warnings expected as "LINE REG" (line numbers within the body, from 1).

    python3 -I tests/nklint_cases.py      prints "N cases, M wrong"

Every case is also checked through `nklint --stdin NAME` (the text on
standard input, as the editor's live lint sends it): the same warnings,
with NAME as the file name, and the same exit status.
"""
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEAD = '%include "fmt.inc"\n%include "str.inc"\n%include "file.inc"\nextern puts\nsection .text\nglobal _start\n'

CASES = [
    ("read after print", """
_start:
    mov rcx, 5
    print "x"
    print "%d", rcx
""", ["4 rcx"]),
    ("rbx survives", """
_start:
    mov rbx, 5
    print "x"
    print "%d", rbx
""", []),
    ("a result is fine", """
_start:
    str_eq "a", "b"
    .if rax == 1
        print "same"
    .endif
""", []),
    ("set again after the macro", """
_start:
    mov rcx, 5
    print "x"
    mov rcx, 6
    print "%d", rcx
""", []),
    ("changed in one branch, read after", """
proc f, x
    mov rdx, [x]
    .if rdx > 3
        print "big"
    .endif
    mov rax, rdx
endproc
""", ["6 rdx"]),
    ("set in both branches", """
proc f, x
    .if qword [x] > 3
        print "big"
        mov rdx, 1
    .else
        mov rdx, 2
    .endif
    mov rax, rdx
endproc
""", []),
    ("read at the top of a loop, changed at its end", """
proc f
    xor ecx, ecx
    .while rcx < 10
        inc rcx
        print "."
    .endw
endproc
""", ["3 rcx", "4 rcx"]),
    ("a loop that keeps its counter in r12", """
proc f
    uses r12
    xor r12d, r12d
    .while r12 < 10
        inc r12
        print "."
    .endw
endproc
""", []),
    ("changed before .break, read after the loop", """
proc f
    mov rsi, 1
    .while 1
        print "x"
        .break
    .endw
    mov rax, rsi
endproc
""", ["7 rsi"]),
    ("a label nobody jumps to: only the line above leads there", """
_start:
    mov rcx, 5
    print "x"
.again:
    print "%d", rcx
""", ["5 rcx"]),
    ("a label reachable from elsewhere (global): no guessing", """
global entry
_start:
    mov rcx, 5
    print "x"
entry:
    print "%d", rcx
""", []),
    ("a loop written with jmp: changed at the bottom, read at the top", """
_start:
    mov rcx, 10
.top:
    mov rax, rcx
    print "."
    dec rbx
    jnz .top
""", ["4 rcx"]),
    ("a jmp loop that keeps its counter in rbx", """
_start:
    mov ebx, 10
.top:
    print "."
    dec rbx
    jnz .top
    sys_exit 0
""", []),
    ("a forward jump brings its state", """
_start:
    mov rdx, 1
    test rax, rax
    jz .skip
    print "x"
.skip:
    mov rax, rdx
""", ["7 rdx"]),
    ("silenced on purpose", """
_start:
    mov rcx, 5
    print "x"
    print "%d", rcx             ; nklint: ok
""", []),
    ("an address in a memory operand", """
_start:
    lea rdi, [rel msg]
    print "x"
    mov al, [rdi + 1]
""", ["4 rdi"]),
    ("call to a C function", """
_start:
    mov r8, 3
    call puts
    mov rax, r8
    mov rbx, rax
""", ["4 r8"]),
    ("syscall changes rcx and r11", """
_start:
    mov rcx, 1
    mov r11, 2
    mov eax, 39
    syscall
    add rax, rcx
    add rax, r11
""", ["6 rcx", "7 r11"]),
    ("xor reg, reg only writes", """
_start:
    print "x"
    xor ecx, ecx
    inc rcx
""", []),
    ("the classic: rax after print_lit (its byte count)", """
_start:
    mov rax, 6
    imul rax, rax, 7
    print_lit "6 * 7 = "
    print_udec rax
""", ["5 rax"]),
    ("a macro call continued with \\ on the next line is one statement", """
_start:
    mov rax, 5
    print "%d %d", rbx, \\
          rax
""", []),
    ("print's byte count wanted on purpose (rax not set before)", """
_start:
    print "hello"
    mov rbx, rax
""", []),
    ("nk_utoa returns rdi as documented", """
_start:
    lea rdi, [rel msg]
    mov rax, 42
    call nk_utoa
    mov byte [rdi], 10
""", []),
    ("read_line returns rax, rdx and rcx", """
_start:
    read_line rbx
    add rax, rdx
    add rax, rcx
""", []),
    ("invoke returns rax and rdx; rcx is gone", """
_start:
    mov rcx, 1
    invoke f2
    add rax, rdx
    add rax, rcx
proc f2
    xor eax, eax
    xor edx, edx
endproc
""", ["5 rcx"]),
    ("a proc that leaves nothing in rax: rax after invoke is stale", """
_start:
    mov rax, 1
    invoke show
    .if rax
        sys_exit 1
    .endif
proc show
    print "x"
endproc
""", ["4 rax"]),
    ("a proc that returns a value: rax after invoke is its result", """
_start:
    invoke two
    .if rax
        sys_exit 1
    .endif
proc two
    print "x"
    return 2
endproc
""", []),
    ("a proc returning a macro's result, then data in its own section", """
_start:
    invoke len
    .if rax
        sys_exit 1
    .endif
proc len
    lea rdi, [.s]
    strlen rdi
[section .rodata]
.s: db "abc", 0
__SECT__
endproc
""", []),
    ("a proc that sets rax on one path only", """
_start:
    invoke half, 1
    .if rax
        sys_exit 1
    .endif
proc half, x
    .if qword [x] == 0
        mov rax, 5
    .endif
endproc
""", ["3 rax"]),
    ("sprint with rax as the buffer: rax is the length after it", """
_start:
    mem_alloc 64
    sprint rax, 64, "%d", 5
    mov rbx, rax
""", ["4 rax"]),
    ("each macro body starts with nothing known", """
%macro one 0
    call rdx
%endmacro
%macro two 0
    mov rax, [rsi]
%endmacro
_start:
    sys_exit 0
""", []),
    ("a note that says \"the `xmm` registers\" covers xmm0-xmm15", """
_start:
    movq xmm3, rax
    sha256 rsi, rcx, rdi
    movq rax, xmm3
""", ["4 xmm3"]),
    ("code after jmp is not reached", """
_start:
    print "x"
    jmp .out
    print "%d", rcx
.out:
    sys_exit 0
""", []),
    ("a hand-written routine has its own rules", """
_start:
    mov rdi, 1
    call helper
    mov rax, rdi
helper:
    inc rdi
    ret
""", []),
    ("a macro of the program itself: unknown, no warning after it", """
%macro my_macro 0
    mov rcx, 1
%endmacro
_start:
    print "x"
    my_macro
    mov rax, rcx
""", []),
    ("rep movsb reads rcx, rsi, rdi", """
_start:
    lea rsi, [rel msg]
    mov ecx, 4
    print "x"
    lea rdi, [rel msg]
    rep movsb
""", ["6 rsi", "6 rcx"]),
    ("xmm registers after print", """
_start:
    movsd xmm2, [rel one]
    print "x"
    addsd xmm2, xmm2
""", ["4 xmm2"]),
    (".repeat / .until reads its condition at the end", """
proc f
    mov rdx, 3
    .repeat
        print "x"
    .until rdx == 0
endproc
""", ["5 rdx"]),
]


def main():
    tmp = tempfile.mkdtemp(prefix="nklint")
    wrong = 0
    for name, body, want in CASES:
        lines = body.strip("\n").split("\n")
        src = HEAD + "\n".join(lines) + "\nsection .data\nmsg: db \"hello\", 0\none: dq 1.0\n"
        path = os.path.join(tmp, "t.asm")
        open(path, "w").write(src)
        r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "nklint"), path],
                           capture_output=True, text=True)
        off = HEAD.count("\n")
        got = []
        for w in r.stderr.splitlines():
            parts = w.split(":")
            got.append("%d %s" % (int(parts[1]) - off, parts[3].split()[0]))
        if sorted(got) != sorted(want):
            wrong += 1
            print("WRONG: %s: want %s, got %s" % (name, want, got))
        name_in = os.path.join(tmp, "unsaved.asm")      # does not exist
        r2 = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "nklint"), "--stdin", name_in],
                            input=src, capture_output=True, text=True)
        if r2.stderr != r.stderr.replace(path, name_in) or r2.returncode != r.returncode:
            wrong += 1
            print("WRONG: %s: --stdin gives %r (exit %d), the file %r (exit %d)"
                  % (name, r2.stderr, r2.returncode, r.stderr, r.returncode))
    print("%d cases, %d wrong" % (len(CASES), wrong))


if __name__ == "__main__":
    main()
