#!/usr/bin/env python3
"""gen_argfuzz.py OUTDIR SEED - random argument placements for ccall, the
syscall argument loader and print; writes argfuzz.asm and argfuzz.expected."""
import random, sys
out, seed = sys.argv[1], int(sys.argv[2])
rnd = random.Random(seed)
REGS = ["rax", "rbx", "rcx", "rdx", "rsi", "rdi", "r8", "r9", "r10", "r11", "r12", "r13", "r14", "r15"]
lines, exp = [], []
data = []
def operand(i, regs_free, val):
    kind = rnd.choice(["reg", "reg", "reg", "imm", "mem", "label"])
    if kind == "reg" and regs_free:
        r = regs_free.pop(rnd.randrange(len(regs_free)))
        return r, [f"    mov {r}, {val}"]
    if kind == "imm" and -2**31 <= val < 2**31:
        return str(val), []
    if kind == "label":
        name = f"lbl{len(data)}"
        data.append(f"{name}: db 0")
        return name, None          # value = address: checked by the asm itself
    name = f"m{len(data)}"
    data.append(f"{name}: dq {val}")
    return f"qword [{name}]", []
for t in range(400):
    n = rnd.randint(1, 6)
    which = rnd.choice(["ccall", "sys", "print"])
    regs_free = REGS[:] if which != "print" else [r for r in REGS]
    vals = [rnd.randint(-2**40, 2**40) for _ in range(n)]
    ops, setup, label_checks = [], [], []
    for i, v in enumerate(vals):
        op, s = operand(i, regs_free, v)
        if s is None:
            label_checks.append((i, op))
            vals[i] = None
        else:
            setup += s
        ops.append(op)
    lines += setup
    if which == "ccall":
        lines.append(f"    ccall probe_c, {', '.join(ops)}")
        regs_out = ["c_rdi", "c_rsi", "c_rdx", "c_rcx", "c_r8", "c_r9"]
    elif which == "sys":
        lines.append(f"    probe_sys {', '.join(ops)}")
        regs_out = ["c_rdi", "c_rsi", "c_rdx", "c_r10", "c_r8", "c_r9"]
    else:
        fmt = " ".join(["%d"] * n)
        lines.append(f'    print "T{t}: {fmt}\\n", {", ".join(ops)}')
        e = []
        for i, v in enumerate(vals):
            e.append("ADDR" if v is None else str(v))
        exp.append((t, e, [op for i, op in label_checks]))
        continue
    for i, v in enumerate(vals):
        if v is None:
            lines.append(f"    lea rax, [{ops[i]}]\n    cmp rax, [{regs_out[i]}]\n    jne mismatch")
        else:
            lines.append(f"    mov rax, {v}\n    cmp rax, [{regs_out[i]}]\n    jne mismatch")
src = '''%include "fmt.inc"
section .data
''' + "\n".join(data) + '''
section .bss
c_rdi: resq 1
c_rsi: resq 1
c_rdx: resq 1
c_rcx: resq 1
c_r8:  resq 1
c_r9:  resq 1
c_r10: resq 1
section .text
global _start
probe_c:                        ; records its six C-ABI argument registers
    mov [c_rdi], rdi
    mov [c_rsi], rsi
    mov [c_rdx], rdx
    mov [c_rcx], rcx
    mov [c_r8], r8
    mov [c_r9], r9
    ret
%macro probe_sys 1-6            ; the syscall loader, recording instead of syscall
  __nk_load_sys %{1:-1}
  mov [c_rdi], rdi
  mov [c_rsi], rsi
  mov [c_rdx], rdx
  mov [c_r10], r10
  mov [c_r8], r8
  mov [c_r9], r9
%endmacro
_start:
''' + "\n".join(lines) + '''
    print "all argument checks passed\\n"
    sys_exit 0
mismatch:
    eprint "ARGUMENT MISMATCH\\n"
    sys_exit 1
'''
open(f"{out}/argfuzz.asm", "w").write(src)
with open(f"{out}/argfuzz.expected", "w") as f:
    for t, e, labels in exp:
        f.write(f"T{t}: " + " ".join(e) + "\n")
print(len(lines))
