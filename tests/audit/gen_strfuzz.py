#!/usr/bin/env python3
"""gen_strfuzz.py OUTDIR SEED - random inputs for parse_*, str_*, next_token;
writes strfuzz.asm and strfuzz.expected (what Python says the answers are)."""
import random, sys
out, seed = sys.argv[1], int(sys.argv[2])
R = random.Random(seed)
M = 2**64
def rstr(alpha=" abcxyz,;-+0123456789\tXYZfF", n=None):
    n = R.randint(0, 12) if n is None else n
    return "".join(R.choice(alpha) for _ in range(n))
def asm_bytes(s):
    return ", ".join(str(ord(c)) for c in s) + (", 0" if s else "0")
data, code, exp = [], [], []
def lbl(s):
    name = f"s{len(data)}"
    data.append(f"{name}: db {asm_bytes(s)}")
    return name
def u64(x): return x % M
def s64(x):
    x %= M
    return x - M if x >= 2**63 else x
for t in range(250):
    kind = R.choice(["udec", "sdec", "hex", "cmp", "find", "chr", "starts", "ends", "copy", "cat", "trim", "upper", "token"])
    if kind in ("udec", "sdec", "hex"):
        pre = R.choice(["", "-", "+", "0x", "0X", " "])
        body = rstr("0123456789abcdefABCDEF" if kind == "hex" else "0123456789", R.randint(0, 22))
        s = pre + body + rstr("g ,z", R.randint(0, 3))
        L = lbl(s)
        code.append(f"    parse_{kind} {L}\n    lea rcx, [{L}]\n    sub rdx, rcx\n    print \"{t} %d %d\\n\", rax, rdx")
        # python model
        i, v = 0, 0
        if kind == "udec":
            while i < len(s) and s[i].isdigit(): v = v * 10 + int(s[i]); i += 1
            exp.append(f"{t} {s64(v)} {i}")
        elif kind == "sdec":
            neg = False
            if i < len(s) and s[i] in "+-": neg = s[i] == "-"; i += 1
            st = i
            while i < len(s) and s[i].isdigit(): v = v * 10 + int(s[i]); i += 1
            if i == st: v, i = 0, 0
            exp.append(f"{t} {s64(-v if neg else v)} {i}")
        else:
            if s[:2] in ("0x", "0X"): i = 2
            st = i
            while i < len(s) and s[i] in "0123456789abcdefABCDEF": v = (v * 16 + int(s[i], 16)) % M; i += 1
            if i == st: v, i = 0, 0
            exp.append(f"{t} {s64(v)} {i}")
    elif kind == "cmp":
        a = rstr("ab", R.randint(0, 4)); b = rstr("ab", R.randint(0, 4))
        A, B = lbl(a), lbl(b)
        code.append(f"    str_cmp {A}, {B}\n    .if rax < 0\n        mov rax, -1\n    .elseif rax > 0\n        mov rax, 1\n    .endif\n    mov rbx, rax\n    str_eq {A}, {B}\n    print \"{t} %d %d\\n\", rbx, rax")
        c = (a > b) - (a < b)
        exp.append(f"{t} {c} {int(a == b)}")
    elif kind == "find":
        h = rstr("abc", R.randint(0, 10)); n = rstr("abc", R.randint(0, 3))
        H, N = lbl(h), lbl(n)
        code.append(f"    str_find {H}, {N}\n    .if rax\n        lea rcx, [{H}]\n        sub rax, rcx\n    .else\n        mov rax, -1\n    .endif\n    print \"{t} %d\\n\", rax")
        exp.append(f"{t} {h.find(n)}")
    elif kind == "chr":
        h = rstr("abc", R.randint(0, 8)); c = R.choice("abcz")
        H = lbl(h)
        code.append(f"    str_chr {H}, '{c}'\n    .if rax\n        lea rcx, [{H}]\n        sub rax, rcx\n    .else\n        mov rax, -1\n    .endif\n    print \"{t} %d\\n\", rax")
        exp.append(f"{t} {h.find(c)}")
    elif kind in ("starts", "ends"):
        h = rstr("ab", R.randint(0, 6)); n = rstr("ab", R.randint(0, 3))
        H, N = lbl(h), lbl(n)
        code.append(f"    str_{kind} {H}, {N}\n    print \"{t} %d\\n\", rax")
        exp.append(f"{t} {int(h.startswith(n) if kind == 'starts' else h.endswith(n))}")
    elif kind in ("copy", "cat"):
        dst0 = rstr("ab", R.randint(0, 6)); src = rstr("xyz", R.randint(0, 10)); size = R.randint(0, 14)
        D0, S = lbl(dst0), lbl(src)
        code.append(f"    mem_set buf, '#', 32\n    str_copy buf, {D0}, 32\n    str_{kind} buf, {S}, {size}\n    mov rbx, rax\n    print \"{t} %d [%s] %c\\n\", rbx, buf, qword [buf + {max(size,1)+0}]")
        # model: strlcpy / strlcat semantics on a 32-byte buffer that holds dst0 then '#' fill
        buf = list(dst0 + "\0" + "#" * (31 - len(dst0)))
        if kind == "copy":
            ret = len(src)
            if size > 0:
                k = min(len(src), size - 1)
                buf[:k] = src[:k]; buf[k] = "\0"
        else:
            dl = 0
            while dl < size and buf[dl] != "\0": dl += 1
            if dl == size:
                ret = size + len(src)
            else:
                room = size - dl
                k = min(len(src), room - 1)
                buf[dl:dl + k] = src[:k]; buf[dl + k] = "\0"
                ret = dl + len(src)
        s_out = "".join(buf).split("\0")[0]
        after = buf[max(size, 1)]
        exp.append(f"{t} {ret} [{s_out}] {after if after != chr(0) else chr(0)}")
    elif kind == "trim":
        s = rstr(" \t ab", R.randint(0, 10))
        S = lbl(s)
        code.append(f"    str_trim {S}\n    mov rbx, rax\n    lea rcx, [{S}]\n    sub rbx, rcx\n    print \"{t} %d %d\\n\", rbx, rdx")
        st = len(s) - len(s.lstrip(" \t\r\n\v\f"))
        ln = len(s.strip(" \t\r\n\v\f"))
        exp.append(f"{t} {st if ln else (len(s) if s.strip(' \t') == '' else st)} {ln}")
    elif kind == "upper":
        s = rstr("aZ09 bY", R.randint(0, 8))
        S = lbl(s)
        code.append(f"    str_copy buf, {S}, 32\n    str_upper buf\n    str_copy buf2, buf, 32\n    str_lower buf\n    print \"{t} [%s] [%s]\\n\", buf2, buf")
        exp.append(f"{t} [{s.upper()}] [{s.lower()}]")
    else:  # token
        s = rstr("ab ,;", R.randint(0, 12)); d = R.choice([" ", ",;", ", ", ";"])
        S, Dl = lbl(s), lbl(d)
        code.append(f"    lea rax, [{S}]\n    mov [cur], rax\n    print \"{t}\"\n.t{t}:\n    next_token cur, {Dl}\n    test rax, rax\n    jz .d{t}\n    print \" <%S>\", rax, rdx\n    jmp .t{t}\n.d{t}:\n    print_nl")
        toks = [x for x in __import__("re").split("[" + __import__("re").escape(d) + "]", s) if x]
        exp.append(f"{t}" + "".join(f" <{x}>" for x in toks))
src = '%include "fmt.inc"\n%include "str.inc"\nsection .data\n' + "\n".join(data) + \
      "\nsection .bss\nbuf: resb 64\nbuf2: resb 64\ncur: resq 1\nsection .text\nglobal _start\n_start:\n" + \
      "\n".join(code) + "\n    sys_exit 0\n"
open(f"{out}/strfuzz.asm", "w").write(src)
open(f"{out}/strfuzz.expected", "w").write("\n".join(exp) + "\n")
