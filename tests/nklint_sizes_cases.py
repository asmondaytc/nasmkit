#!/usr/bin/env python3
"""tests/nklint_sizes_cases.py - nklint's size checks (tools/nklint_sizes.py):
memory accesses that do not fit the struct field or data label they
address. Each case is a small program; the expected warnings are given as
"LINE text-that-must-appear" (lines counted in the case's own text, from 1).

    python3 -I tests/nklint_sizes_cases.py      prints "N cases, M wrong"
"""
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEAD = '''%include "fmt.inc"
%include "buf.inc"
struc Item
  .flag:  resb 1
  .pad:   resb 3
  .count: resd 1
  .total: resq 1
  .name:  resb 32
endstruc
struc Out
  .buf:    resb NkBuf_size
  .locked: resq 1
endstruc
section .data
x:     dd 7
big:   dq 1
tbl:   dw 1, 2, 3, 4
nums:  dd 1, 2, 3, 4, 5, 6, 7, 8
name:  db "hello", 0
section .bss
buffer: resb 64
section .text
global _start
_start:
'''

CASES = [
    ("8 bytes written into a 1-byte field", "    mov [rbx + Item.flag], rax\n",
     ["1 writes 8 bytes at Item.flag, which has 1: overwrites Item.pad"]),
    ("a 4-byte read from an 8-byte field", "    mov eax, [rbx + Item.total]\n",
     ["1 reads 4 of the 8 bytes of Item.total"]),
    ("the same read with its size written: meant", "    mov eax, dword [rbx + Item.total]\n", []),
    ("one byte written into an 8-byte field", "    mov byte [rbx + Item.total], 1\n",
     ["1 writes 1 of the 8 bytes of Item.total (the other 7 keep their old value)"]),
    ("a field of the right size", "    mov [rbx + Item.count], eax\n    mov al, [rbx + Item.flag]\n", []),
    ("8 bytes read from a dword field run into the next", "    mov rax, [rbx + Item.count]\n",
     ["1 reads 8 bytes at Item.count, which has 4: also reads Item.total"]),
    ("a macro argument is read as 8 bytes", '    print "%d", qword [rbx + Item.flag]\n',
     ["1 a macro argument is read as 8 bytes, but Item.flag is 1 byte"]),
    ("a dd variable read as 8 bytes", "    mov rax, [x]\n",
     ["1 reads 8 bytes at x, which has 4: also reads the data after x"]),
    ("a dd variable written as 4 bytes", "    mov [x], eax\n    add dword [x], 1\n", []),
    ("a dq written with a dword", "    mov dword [big], 5\n",
     ["1 writes 4 of the 8 bytes of big"]),
    ("buffers: any size", "    mov rax, [buffer]\n    mov [buffer + 8], eax\n    mov al, [name + 2]\n", []),
    ("inside a field (an offset into it)", "    mov eax, [rbx + Item.total + 4]\n", []),
    ("an offset that reaches the next field", "    mov eax, [rbx + Item.flag + 4]\n", []),
    ("an indexed word array read with 4 bytes", "    mov eax, [tbl + rcx*2]\n",
     ["1 reads 4 bytes of tbl, an array of 2-byte items: each access spans 2 items"]),
    ("a vector load of an array: SIMD, fine", "    movdqu xmm0, [nums + rcx*4]\n", []),
    ("a kit struct from an include: NkBuf.len is 8 bytes", "    mov eax, [rdi + NkBuf.len]\n",
     ["1 reads 4 of the 8 bytes of NkBuf.len"]),
    ("a struct inside a struct", "    mov [rbx + Out.buf + NkBuf.len], ecx\n",
     ["1 writes 4 of the 8 bytes of NkBuf.len"]),
    ("movsd reads 8 bytes from a dd", "    movsd xmm0, [x]\n",
     ["1 reads 8 bytes at x, which has 4"]),
    ("pop writes 8 bytes", "    pop qword [rbx + Item.count]\n",
     ["1 writes 8 bytes at Item.count, which has 4"]),
    ("silenced on purpose", "    mov rax, [x]                ; nklint: ok\n", []),
    ("lea does not access memory", "    lea rax, [rbx + Item.flag]\n", []),
    ("movzx with a size word", "    movzx eax, byte [rbx + Item.flag]\n", []),
]


def run(body, extra=()):
    tmp = tempfile.mkdtemp(prefix="nksz")
    path = os.path.join(tmp, "t.asm")
    open(path, "w").write(HEAD + body + "    sys_exit 0\n")
    r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "nklint"), *extra, path],
                       capture_output=True, text=True)
    off = HEAD.count("\n")
    got = []
    for w in r.stderr.splitlines():
        parts = w.split(":", 3)
        if len(parts) == 4 and parts[2].strip() == "warning":
            got.append("%d %s" % (int(parts[1]) - off, parts[3].strip().replace(" [nklint]", "")))
    return got, r


def main():
    wrong = 0
    for name, body, want in CASES:
        got, r = run(body)
        ok = len(got) == len(want) and all(any(g.startswith(w) for g in got) for w in want)
        if not ok:
            wrong += 1
            print("WRONG: %s: want %s, got %s %s" % (name, want, got, r.stderr[-300:] if not got else ""))
    # --no-sizes turns them off
    got, _ = run("    mov [rbx + Item.flag], rax\n", ["--no-sizes"])
    if got:
        wrong += 1
        print("WRONG: --no-sizes: got %s" % got)
    print("%d cases, %d wrong" % (len(CASES) + 1, wrong))


if __name__ == "__main__":
    main()
