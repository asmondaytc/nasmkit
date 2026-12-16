#!/usr/bin/env python3
"""tests/nklint_types_cases.py - nklint's pointer types: a field of one
struct used through a register that points to another.

    python3 -I tests/nklint_types_cases.py      prints "N cases, M wrong"
"""
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEAD = '''%include "fmt.inc"
%include "heap.inc"
%include "vec.inc"
%include "buf.inc"
struc Item
  .flag:  resb 1
  .pad:   resb 7
  .total: resq 1
endstruc
struc File
  .size:  resq 1
  .state: resq 1
endstruc
struc Node
  .value: resq 1
  .next:  resq 1                ; Node*
endstruc
struc Out
  .buf:    resb NkBuf_size
  .locked: resq 1
endstruc
section .bss
items:  resb Item_size * 10
files:  resb Vec_size
one:    resb File_size
section .text
global _start
_start:
'''

W = "points to"
CASES = [
    ("mem_alloc gives the type; a field of another struct",
     "    mem_alloc Item_size\n    mov rbx, rax\n    mov qword [rbx + File.state], 1\n", ["3 rbx points to an Item (line 2), but File.state is a field of File"]),
    ("the right struct: nothing", "    mem_alloc Item_size\n    mov rbx, rax\n    mov byte [rbx + Item.flag], 1\n", []),
    ("the type survives a macro in rbx", "    mem_alloc File_size\n    mov rbx, rax\n    print \"x\"\n    mov qword [rbx + Item.total], 1\n",
     ["4 rbx points to a File"]),
    ("vec_init declares the element type of vec_at", "    vec_init files, File_size\n    vec_at files, 0\n    mov byte [rax + Item.flag], 1\n",
     ["3 rax points to a File"]),
    ("lea of a resb Item_size array", "    lea rbx, [items]\n    mov rax, [rbx + File.size]\n", ["2 rbx points to an Item (line 1)"]),
    ("stepping by Item_size keeps the type", "    lea rbx, [items]\n    add rbx, Item_size\n    mov rax, [rbx + File.size]\n",
     ["3 rbx points to an Item (line 2)"]),
    ("an indexed element keeps the type", "    lea rbx, [items]\n    lea rdx, [rbx + rcx*Item_size]\n    mov rax, [rdx + File.size]\n",
     ["3 rdx points to an Item"]),
    ("a comment says what a register points to", "    ; rbx: File*\n    mov byte [rbx + Item.flag], 1\n", ["2 rbx points to a File (line 1)"]),
    ("a proc argument with a type", "proc f, it                      ; it: Item*\n    mov rbx, [it]\n    mov rax, [rbx + File.size]\nendproc\n",
     ["3 rbx points to an Item"]),
    ("a pointer field (; Node*)", "    mem_alloc Node_size\n    mov rbx, rax\n    mov rbx, [rbx + Node.next]\n    mov al, [rbx + Item.flag]\n",
     ["4 rbx points to a Node (line 3)"]),
    ("a struct inside a struct", "    mem_alloc Out_size\n    mov rbx, rax\n    lea rdi, [rbx + Out.buf]\n    mov rax, [rdi + NkBuf.len]\n    mov rax, [rdi + Out.locked]\n",
     ["5 rdi points to a NkBuf (line 3), but Out.locked is a field of Out"]),
    ("the struct field path from the struct itself", "    mem_alloc Out_size\n    mov rbx, rax\n    mov rax, [rbx + Out.buf + NkBuf.len]\n", []),
    ("two branches that disagree: no guess", "    mem_alloc File_size\n    mov rbx, rax\n    .if rcx == 0\n        mem_alloc Item_size\n        mov rbx, rax\n    .endif\n    mov rax, [rbx + File.size]\n", []),
    ("both branches agree: the type is kept", "    .if rcx == 0\n        mem_alloc Item_size\n    .else\n        mem_alloc Item_size\n    .endif\n    mov rbx, rax\n    mov rax, [rbx + File.size]\n",
     ["7 rbx points to an Item"]),
    ("after a label reached from elsewhere: no guess", "    mem_alloc Item_size\n    mov rbx, rax\nglobal entry\nentry:\n    mov rax, [rbx + File.size]\n", []),
    ("a new value forgets the old type", "    mem_alloc Item_size\n    mov rbx, rax\n    mov rbx, [rcx]\n    mov rax, [rbx + File.size]\n", []),
    ("silenced on purpose", "    mem_alloc Item_size\n    mov rbx, rax\n    mov rax, [rbx + File.size]   ; nklint: ok\n", []),
]


def main():
    wrong = 0
    for name, body, want in CASES:
        tmp = tempfile.mkdtemp(prefix="nkty")
        path = os.path.join(tmp, "t.asm")
        open(path, "w").write(HEAD + body + "    sys_exit 0\n")
        r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "nklint"), path],
                           capture_output=True, text=True)
        off = HEAD.count("\n")
        got = []
        for w in r.stderr.splitlines():
            parts = w.split(":", 3)
            if len(parts) == 4 and W in parts[3]:
                msg = re.sub(r"\(line (\d+)\)", lambda m: "(line %d)" % (int(m.group(1)) - off), parts[3].strip())
                got.append("%d %s" % (int(parts[1]) - off, msg))
        ok = len(got) == len(want) and all(any(g.startswith(x) for g in got) for x in want)
        if not ok:
            wrong += 1
            print("WRONG: %s: want %s, got %s %s" % (name, want, got, "" if got else r.stderr[-400:]))
    print("%d cases, %d wrong" % (len(CASES), wrong))


if __name__ == "__main__":
    main()
