#!/usr/bin/env python3
"""tests/nklint_state_cases.py - `nklint --state FILE LINE [REG]`: what nklint
knows about a register just before a line (the Lite XL hover uses it). Each
case: the body of _start or of a proc, a line within the body (from 1), a
register (or None: every register) and the lines expected in the output
(each must appear exactly; line numbers in them are within the body too).

    python3 -I tests/nklint_state_cases.py      prints "N cases, M wrong"
"""
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEAD = '%include "fmt.inc"\n%include "str.inc"\n%include "proc.inc"\nsection .text\nglobal _start\n'
OFF = HEAD.count("\n")

CASES = [
    ("your value", """
_start:
    mov rbx, 5
    mov rcx, 6
    print "x"
""", 4, "rbx", ["rbx: your value, set on line 2"]),
    ("changed by a macro", """
_start:
    mov rcx, 5
    print "x"
    print "%d", rcx
""", 4, "ecx", ["rcx: changed by `print` on line 3"]),
    ("a macro's result", """
_start:
    strlen rbx
    mov rdi, rax
""", 3, "rax", ["rax: the result of `strlen` on line 2"]),
    ("nothing known after a label", """
_start:
    mov rbx, 1
    call far_away
    mov rdi, 2
far_away:
    mov rax, rbx
    ret
""", 6, "rbx", ["rbx: nothing known (after the label far_away, line 5 (reached from elsewhere))"]),
    ("start of a proc", """
proc f, x
    mov rax, [x]
endproc
""", 2, "rdi", ["rdi: nothing known (after the start of proc f, line 1)"]),
    ("set in both branches: both lines", """
proc f, x
    .if qword [x] > 3
        mov rdx, 1
    .else
        mov rdx, 2
    .endif
    mov rax, rdx
endproc
""", 7, "rdx", ["rdx: your value, set on lines 3 or 5"]),
    ("set in one branch only: not known", """
proc f, x
    .if qword [x] > 3
        mov rdx, 1
    .endif
    mov rax, rdx
endproc
""", 5, "dl", ["rdx: nothing known (after the start of proc f, line 1)"]),
    ("changed in a branch wins", """
proc f, x
    mov rdx, 1
    .if qword [x] > 3
        print "big"
    .endif
    mov rax, rdx
endproc
""", 6, "rdx", ["rdx: changed by `print` on line 4"]),
    ("loop: the counter changed at the end of the body", """
proc f
    xor ecx, ecx
    .while rcx < 10
        inc rcx
        print "."
    .endw
endproc
""", 4, "rcx", ["rcx: changed by `print` on line 5"]),
    ("after a conditional .break the loop goes on", """
proc f
    uses rbx
    mov rbx, 3
    .while 1
        .break rbx == 0
        dec rbx
    .endw
endproc
""", 6, "rbx", ["rbx: your value, set on lines 3 or 6"]),
    ("syscall", """
_start:
    mov eax, 39
    syscall
    mov rdi, rax
""", 4, None, ["rax: the result of `syscall` on line 3", "rcx: changed by `syscall` on line 3",
               "r11: changed by `syscall` on line 3"]),
    ("call: result and changed", """
_start:
    mov rsi, 1
    call nk_utoa
    mov rbx, rax
""", 4, None, ["rax: the result of `call nk_utoa` on line 3", "rdi: the result of `call nk_utoa` on line 3",
               "rsi: changed by `call nk_utoa` on line 3"]),
    ("unreachable", """
proc f
    return 1
    mov rax, 2
endproc
""", 3, "rax", ["unreachable (no path leads here: after a jump, return or the end of a proc)"]),
    ("a blank line: the next statement", """
_start:
    mov r12, 7

    mov rax, r12
""", 3, "r12", ["r12: your value, set on line 2"]),
    ("xmm", """
_start:
    pxor xmm3, xmm3
    print "x"
""", 3, "xmm3", ["xmm3: your value, set on line 2"]),
    ("not a register", """
_start:
    nop
""", 2, "foo", ["foo: not a register"]),
]


def main():
    tmp = tempfile.mkdtemp(prefix="nklintstate")
    wrong = 0
    path = os.path.join(tmp, "t.asm")
    for name, body, line, reg, want in CASES:
        src = HEAD + body.strip("\n") + "\nsection .data\nmsg: db \"hello\", 0\n"
        open(path, "w").write(src)
        cmd = [sys.executable, "-I", os.path.join(ROOT, "tools", "nklint"), "--state", path, str(line + OFF)]
        if reg:
            cmd.append(reg)
        r = subprocess.run(cmd, capture_output=True, text=True)
        # line numbers in the output back to body lines
        got = [re.sub(r"(lines? |line |, line )(\d+)", lambda m: m.group(1) + str(int(m.group(2)) - OFF), l)
               for l in r.stdout.splitlines()]
        got = [re.sub(r"(\d+) or (\d+)", lambda m: "%s or %d" % (m.group(1), int(m.group(2)) - OFF), l) for l in got]
        if r.returncode != 0 or any(w not in got for w in want) or (reg and len(got) != 1):
            wrong += 1
            print("WRONG: %s: want %s, got %s %s" % (name, want, got, r.stderr.strip()))
    # --stdin: the text from standard input, the path only for its folder
    src = HEAD + "_start:\n    mov rbx, 1\n    nop\n"
    r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "nklint"), "--state", "--stdin",
                        os.path.join(tmp, "unsaved.asm"), str(OFF + 3), "rbx"], input=src, capture_output=True, text=True)
    if r.stdout.strip() != "rbx: your value, set on line %d" % (OFF + 2):
        wrong += 1
        print("WRONG: --stdin: %r %r" % (r.stdout, r.stderr))
    r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "nklint"), "--state", path],
                       capture_output=True, text=True)
    if r.returncode != 2 or "usage" not in r.stderr:
        wrong += 1
        print("WRONG: no line: %r" % r.stderr)
    print("%d cases, %d wrong" % (len(CASES) + 2, wrong))


if __name__ == "__main__":
    main()
