"""nklint_sizes - the size checks of nklint: memory accesses that do not fit
the struct field or the data label they address.

    mov [rbx + Item.flag], rax      ; flag is 1 byte: 8 written, 7 too many
    mov eax, [rbx + Item.count]     ; count is 8 bytes: only 4 read
    print "%d", qword [x]           ; x is dd: a macro argument reads 8 bytes

What a field or label holds comes from `struc ... endstruc` and from data
definitions (db/dw/dd/dq, resb/resw/resd/resq ..., times) in the file and
the files it %includes (the kit's include/ too, so NkBuf.len, Vec.data ...
are known). How many bytes an access touches comes from a size word
(byte/word/dword/qword ...), the register on the other side (eax: 4), the
instruction (movsd: 8, movss: 4, push/pop: 8 ...), or, for an argument of a
nasmkit macro, 8 (macros read their arguments as qwords). Buffers (resb N,
db "text", a field of resb SOME_size) are left alone: anything may be read
from or written to them. Unknown sizes are never guessed: such a line is
skipped.
"""
import os
import re

SIZES = {"byte": 1, "word": 2, "dword": 4, "qword": 8, "tword": 10,
         "oword": 16, "yword": 32, "zword": 64}
DATA = {"db": 1, "dw": 2, "dd": 4, "dq": 8, "dt": 10, "do": 16, "dy": 32, "dz": 64}
RES = {"resb": 1, "resw": 2, "resd": 4, "resq": 8, "rest": 10, "reso": 16, "resy": 32, "resz": 64}

REG_SIZE = {}
for r64, r32, r16, r8 in (("rax", "eax", "ax", "al"), ("rbx", "ebx", "bx", "bl"),
                          ("rcx", "ecx", "cx", "cl"), ("rdx", "edx", "dx", "dl"),
                          ("rsi", "esi", "si", "sil"), ("rdi", "edi", "di", "dil"),
                          ("rbp", "ebp", "bp", "bpl"), ("rsp", "esp", "sp", "spl")):
    REG_SIZE.update({r64: 8, r32: 4, r16: 2, r8: 1})
REG_SIZE.update({"ah": 1, "bh": 1, "ch": 1, "dh": 1})
for i in range(8, 16):
    REG_SIZE.update({"r%d" % i: 8, "r%dd" % i: 4, "r%dw" % i: 2, "r%db" % i: 1})
for i in range(32):
    REG_SIZE.update({"xmm%d" % i: 16, "ymm%d" % i: 32, "zmm%d" % i: 64})

# instructions whose memory operand size is fixed (scalar SSE and the like)
FIXED = {}
for n in ("movsd", "addsd", "subsd", "mulsd", "divsd", "ucomisd", "comisd", "sqrtsd",
          "cvtsd2si", "cvttsd2si", "cvtsd2ss", "maxsd", "minsd", "movq", "vmovsd", "vaddsd",
          "vsubsd", "vmulsd", "vdivsd", "vucomisd", "vmovq", "movhpd", "movlpd", "movhps", "movlps"):
    FIXED[n] = 8
for n in ("movss", "addss", "subss", "mulss", "divss", "ucomiss", "comiss", "sqrtss",
          "cvtss2si", "cvttss2si", "cvtss2sd", "maxss", "minss", "movd", "vmovss", "vmovd"):
    FIXED[n] = 4
for n in ("movsxd",):
    FIXED[n] = 4
WRITE_DEST = {"mov", "add", "sub", "and", "or", "xor", "adc", "sbb", "inc", "dec", "neg", "not",
              "shl", "shr", "sar", "sal", "rol", "ror", "rcl", "rcr", "pop", "xchg", "xadd",
              "cmpxchg", "movsd", "movss", "movq", "movd", "movdqu", "movdqa", "movups",
              "movaps", "movupd", "movapd", "vmovdqu", "vmovdqa", "vmovups", "vmovaps",
              "vmovsd", "vmovss", "vmovq", "vmovd", "movnti", "movntdq", "stosq", "bts", "btr", "btc"}
MEM_RE = re.compile(r"(?:\b(byte|word|dword|qword|tword|oword|yword|zword)\s+)?\[([^\]]*)\]", re.I)


def strip_comment(line):
    q = None
    for i, ch in enumerate(line):
        if q:
            if ch == q:
                q = None
        elif ch in "'\"`":
            q = ch
        elif ch == ";":
            return line[:i]
    return line


class Tables:
    """structs, data labels and constants from a file and its includes"""

    def __init__(self, kit_root):
        self.kit = kit_root
        self.consts = {}            # name -> expression text
        self.structs = {}           # name -> list of fields (name, off, elem, count, blob)
        self.labels = {}            # name -> (elem, count, blob)
        self.label_types = {}       # name -> struct it holds (resb X_size, istruc X)
        self.field_types = {}       # (struct, field) -> struct embedded there
        self.field_ptrs = {}        # (struct, field) -> struct it points to (; X* comment)
        self.seen = set()

    # ---- numbers ------------------------------------------------------------------
    def value(self, expr, depth=0):
        """the value of a constant expression, or None"""
        if expr is None or depth > 20:
            return None
        e = expr.strip()
        if not e:
            return None
        def name(m):
            n = m.group(0)
            if re.fullmatch(r"0x[0-9a-fA-F_]+|[0-9][0-9_]*|[0-9][0-9a-fA-F_]*h|0b[01_]+", n):
                return n
            if n.endswith("_size") and n[:-5] in self.structs:
                fields = self.structs[n[:-5]]
                size = self.struct_size(n[:-5])
                return str(size) if size is not None else "None"
            if n in self.consts:
                v = self.value(self.consts[n], depth + 1)
                return str(v) if v is not None else "None"
            return "None"
        e2 = re.sub(r"[A-Za-z_.?$][\w.?$#@~]*|0x[0-9a-fA-F_]+|[0-9][0-9a-fA-F_]*h|[0-9][0-9_]*", name, e)
        if "None" in e2 or re.search(r"[^\d\sxXa-fA-F_hb()+\-*/<>%|&~]", e2):
            return None
        e2 = re.sub(r"\b([0-9][0-9a-fA-F_]*)h\b", r"0x\1", e2)
        e2 = e2.replace("_", "").replace("/", "//")
        try:
            v = eval(e2, {"__builtins__": {}}, {})
            return int(v)
        except Exception:
            return None

    def struct_size(self, name):
        fields = self.structs.get(name)
        if fields is None:
            return None
        return fields.size if hasattr(fields, "size") else None

    # ---- reading files ------------------------------------------------------------
    def include_dirs(self, path):
        here = os.path.dirname(os.path.abspath(path))
        dirs = [here, os.path.join(here, "include"), os.path.join(os.path.dirname(here), "include")]
        d = here
        while True:
            cfg = os.path.join(d, "nkproject")
            if os.path.isfile(cfg):
                for line in open(cfg, errors="replace"):
                    m = re.match(r"\s*include\s*=\s*(.*)", line)
                    if m:
                        dirs += [os.path.join(d, x) for x in m.group(1).split()]
                break
            up = os.path.dirname(d)
            if up == d:
                break
            d = up
        dirs.append(os.path.join(self.kit, "include"))
        return dirs

    def read(self, path, text=None):
        path = os.path.abspath(path)
        if path in self.seen:
            return
        self.seen.add(path)
        if text is None:
            try:
                text = open(path, errors="replace").read()
            except OSError:
                return
        dirs = self.include_dirs(path)
        lines = text.split("\n")
        cur = None                  # the struc being read: [name, fields, offset]
        in_macro = 0
        for raw in lines:
            line = strip_comment(raw).strip()
            if not line:
                continue
            comment = raw[len(strip_comment(raw)):]
            low = line.lower()
            m = re.match(r'%include\s+["<]([^">]+)[">]', line)
            if m:
                for d in dirs:
                    p = os.path.join(d, m.group(1))
                    if os.path.isfile(p):
                        self.read(p)
                        break
                continue
            if re.match(r"%i?macro\b", low):
                in_macro += 1
                continue
            if re.match(r"%endmacro\b", low):
                in_macro = max(0, in_macro - 1)
                continue
            if in_macro:
                continue
            m = re.match(r"%(?:x?i?define|assign)\s+([A-Za-z_.?$][\w.?$#@~]*)\s+(.+)$", line)
            if m:
                self.consts.setdefault(m.group(1), m.group(2))
                continue
            m = re.match(r"([A-Za-z_.?$][\w.?$#@~]*)\s*:?\s+equ\s+(.+)$", line, re.I)
            if m:
                self.consts.setdefault(m.group(1), m.group(2))
                continue
            m = re.match(r"struc\s+([A-Za-z_][\w]*)", line, re.I)
            if m:
                cur = [m.group(1), [], 0]
                continue
            if re.match(r"endstruc\b", low):
                if cur:
                    fl = Fields(cur[1])
                    fl.size = cur[2]
                    self.structs[cur[0]] = fl
                cur = None
                continue
            if cur is not None:
                m = re.match(r"alignb\s+(.+)$", line, re.I)
                if m:
                    a = self.value(m.group(1))
                    if a and cur[2] is not None:
                        cur[2] = (cur[2] + a - 1) // a * a
                    elif not a:
                        cur[2] = None
                    continue
                m = re.match(r"(\.[\w]+)\s*:?\s*(res[bwdqtoyz])\s+(.+)$", line, re.I)
                if m:
                    emb = re.fullmatch(r"\s*([A-Za-z_]\w*)_size(\s*\*\s*\S+)?\s*", m.group(3))
                    if emb and m.group(2).lower() == "resb":
                        self.field_types[(cur[0], m.group(1)[1:])] = emb.group(1)
                    ptr = re.search(r"(?:->\s*([A-Za-z_]\w*)|\b([A-Za-z_]\w*)\s*\*)", comment)
                    if ptr and m.group(2).lower() == "resq":
                        self.field_ptrs[(cur[0], m.group(1)[1:])] = ptr.group(1) or ptr.group(2)
                    elem = RES[m.group(2).lower()]
                    count = self.value(m.group(3))
                    blob = elem == 1 and (count is None or count != 1)
                    blob = blob or bool(re.search(r"_size\b", m.group(3)))
                    if cur[2] is not None:
                        cur[1].append((m.group(1)[1:], cur[2], elem, count, blob))
                    if cur[2] is not None and count is not None:
                        cur[2] += elem * count
                    else:
                        cur[2] = None
                    continue
                m = re.match(r"(\.[\w]+)\s*:?\s*$", line)
                if m and cur[2] is not None:
                    cur[1].append((m.group(1)[1:], cur[2], 0, 0, True))     # a bare label
                continue
            # data labels (in this file and its includes)
            m = re.match(r"([A-Za-z_]\w*)\s*:?\s+istruc\s+([A-Za-z_]\w*)", line, re.I)
            if m:
                self.label_types[m.group(1)] = m.group(2)
                continue
            m = re.match(r"([A-Za-z_]\w*)\s*:?\s+resb\s+([A-Za-z_]\w*)_size\b", line, re.I)
            if m:
                self.label_types[m.group(1)] = m.group(2)
            m = re.match(r"([A-Za-z_][\w]*)\s*:?\s+(times\s+(\S+)\s+)?(d[bwdqtoyz]|res[bwdqtoyz])\s+(.*)$", line, re.I)
            if m and m.group(1).lower() not in DATA and m.group(1).lower() not in RES:
                name, times, kind, rest = m.group(1), m.group(3), m.group(4).lower(), m.group(5)
                if kind in DATA:
                    elem = DATA[kind]
                    items = [x for x in re.split(r",(?=(?:[^'\"`]*['\"`][^'\"`]*['\"`])*[^'\"`]*$)", rest) if x.strip()]
                    has_str = any(re.search(r"['\"`]", x) for x in items)
                    count = len(items)
                    blob = (elem == 1 and (has_str or count != 1)) or (has_str and elem == 1)
                else:
                    elem = RES[kind]
                    count = self.value(rest)
                    blob = elem == 1 and count != 1
                if times:
                    t = self.value(times)
                    count = None if t is None or count is None else t * count
                    if elem == 1:
                        blob = True
                self.labels.setdefault(name, (elem, count, blob))


class Fields(list):
    size = None


def kit_macros(table):
    return set(table.keys()) if table else set()


def check(path, text, kit_root, macro_names, quiet_lines=()):
    """warnings (line number, message) for one file's text; a line this
    module cannot understand is skipped, never an error"""
    try:
        return _check(path, text, kit_root, macro_names)
    except RecursionError:
        return []


def _check(path, text, kit_root, macro_names):
    t = Tables(kit_root)
    t.read(path, text)
    out = []
    in_macro = 0
    in_struc = False
    lines = text.split("\n")
    i = 0
    while i < len(lines):
        lineno = i + 1
        raw = lines[i]
        # a line continued with a backslash is one statement
        while strip_comment(raw).rstrip().endswith("\\") and i + 1 < len(lines):
            raw = strip_comment(raw).rstrip()[:-1] + " " + lines[i + 1]
            i += 1
        i += 1
        if "nklint: ok" in raw:
            continue
        line = strip_comment(raw).strip()
        if not line:
            continue
        low = line.lower()
        if re.match(r"%i?macro\b", low):
            in_macro += 1
            continue
        if re.match(r"%endmacro\b", low):
            in_macro = max(0, in_macro - 1)
            continue
        if in_macro or line.startswith("%"):
            continue
        if re.match(r"struc\b", low):
            in_struc = True
        if re.match(r"endstruc\b", low):
            in_struc = False
            continue
        if in_struc:
            continue
        m = re.match(r"([A-Za-z_.?$][\w.?$#@~]*):\s*(.*)$", line)
        if m:
            line = m.group(2).strip()
            if not line:
                continue
        parts = line.split(None, 1)
        mnem = parts[0].lower() if not parts[0].startswith(".") else parts[0]
        rest = parts[1] if len(parts) > 1 else ""
        if mnem in DATA or mnem in RES or mnem in ("lea", "section", "global", "extern", "times",
                                                   "align", "alignb", "default", "bits", "istruc",
                                                   "iend", "at", "prefetcht0", "prefetchnta"):
            continue
        if len(parts) > 1 and parts[1].split(None, 1)[0].lower() in DATA:
            continue
        is_macro = mnem in macro_names or mnem.startswith(".")
        ops = split_ops(rest)
        for k, op in enumerate(ops):
            for mm in MEM_RE.finditer(op):
                kw, inside = mm.group(1), mm.group(2)
                try:
                    target = resolve(t, inside)
                    if target is None:
                        continue
                    size, how = access_size(mnem, ops, k, kw, is_macro)
                except (KeyError, ValueError, IndexError, ZeroDivisionError):
                    continue
                if size is None:
                    continue
                write = (not is_macro) and k == 0 and (mnem in WRITE_DEST or mnem.startswith("set"))
                msg = judge(target, size, write, how)
                if msg:
                    out.append((lineno, msg))
    return out


def split_ops(s):
    out, cur, depth, q = [], "", 0, None
    for ch in s:
        if q:
            cur += ch
            if ch == q:
                q = None
            continue
        if ch in "'\"`":
            q = ch
        elif ch in "[(":
            depth += 1
        elif ch in "])":
            depth -= 1
        elif ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
            continue
        cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def resolve(t, inside):
    """what an address points at: dict(kind, name, field_name, start, elem,
    count, end, next) or None when it is not known exactly"""
    terms = re.findall(r"([+-]?)\s*([^+\-]+)", inside.replace(" ", ""))
    refs, delta, indexed = [], 0, False
    for sign, term in terms:
        term = term.strip()
        if not term:
            continue
        if term.lower() in ("rel", "abs"):
            continue
        if term.lower().startswith("rel") and term[3:] and not term[3:3+1].isalnum():
            term = term[3:]
        if "*" in term:
            indexed = True
            continue
        if term.lower() in REG_SIZE:
            continue
        m = re.fullmatch(r"([A-Za-z_][\w]*)\.([\w]+)", term)
        if m and m.group(1) in t.structs:
            refs.append(("field", m.group(1), m.group(2)))
            continue
        if re.fullmatch(r"[A-Za-z_][\w]*", term) and term in t.labels:
            refs.append(("label", term, None))
            continue
        v = t.value(term)
        if v is None:
            return None             # something we cannot evaluate
        delta += -v if sign == "-" else v
    if not refs:
        return None
    kind, name, field = refs[-1]
    if kind == "field":
        fields = t.structs[name]
        f = [x for x in fields if x[0] == field]
        if not f:
            return None
        fname, off, elem, count, blob = f[0]
        if blob or count is None or elem == 0:
            return None
        start = off + delta
        # the field the access starts in (a delta can reach a later field)
        hit = None
        for x in fields:
            if x[4] or x[3] is None or x[2] == 0:
                continue
            if x[1] <= start < x[1] + x[2] * x[3]:
                hit = x
                break
        if hit is None:
            return None
        fname, off, elem, count, blob = hit
        later = [x for x in fields if x[1] >= off + elem * count and x[2] > 0]
        nxt = "%s.%s" % (name, later[0][0]) if later else "the end of %s" % name
        return {"what": "%s.%s" % (name, fname), "start": start, "fstart": off, "elem": elem,
                "count": count, "end": off + elem * count, "next": nxt, "indexed": indexed}
    elem, count, blob = t.labels[name]
    if blob or count is None:
        return None
    if delta < 0 or delta >= elem * count:
        return None                 # addressing past the label on purpose
    return {"what": name, "start": delta, "fstart": 0, "elem": elem, "count": count,
            "end": elem * count, "next": "the data after %s" % name, "indexed": indexed}


def access_size(mnem, ops, k, kw, is_macro):
    if is_macro and not mnem.startswith(".") and (not kw or kw.lower() == "qword"):
        return 8, "macro"           # macros read their arguments as qwords
    if kw:
        return SIZES[kw.lower()], "kw"
    if is_macro:
        if mnem.startswith("."):
            return None, None       # .if needs a size word anyway
        return 8, "macro"
    if mnem in FIXED:
        return FIXED[mnem], "insn"
    if mnem in ("push", "pop", "call", "jmp"):
        return 8, "insn"
    if mnem in ("movzx", "movsx"):
        return None, None
    # the register on the other side ({k1}{z} and the like taken off)
    regs = [re.sub(r"\{[^}]*\}", "", o).strip().lower() for o in ops]
    for j, o in enumerate(regs):
        if j != k and o in REG_SIZE and not o.startswith(("xmm", "ymm", "zmm")):
            return REG_SIZE[o], "reg"
    for j, o in enumerate(regs):
        if j != k and o in REG_SIZE and mnem.startswith(("movdq", "vmovdq", "movup", "movap", "vmovup", "vmovap")):
            return REG_SIZE[o], "reg"
    return None, None


def judge(tg, size, write, how):
    elem = tg["elem"]
    within = (tg["start"] - tg["fstart"]) % elem if elem else 0
    if size >= 16 and tg["count"] > 1 and size % elem == 0:
        return None                 # a vector load or store of several items (SIMD)
    if tg["indexed"] and tg["count"] > 1:
        # an array indexed by a register: compare with one element
        if size > elem:
            return ("%s %d bytes of %s, an array of %d-byte items: each access spans %d items"
                    % ("writes" if write else "reads", size, tg["what"], elem, (size + elem - 1) // elem))
        if write and size < elem:
            return ("writes %d of the %d bytes of each %s item (the rest keep their old value)"
                    % (size, elem, tg["what"]))
        return None
    end = tg["start"] + size
    if end > tg["end"]:
        if how == "macro":
            return ("a macro argument is read as 8 bytes, but %s is %d byte%s: the rest is %s "
                    "(load it into a register first: movzx/movsx or mov with the right size)"
                    % (tg["what"], tg["end"] - tg["start"], "" if tg["end"] - tg["start"] == 1 else "s", tg["next"]))
        return ("%s %d bytes at %s, which has %d: %s %s"
                % ("writes" if write else "reads", size, tg["what"], tg["end"] - tg["start"],
                   "overwrites" if write else "also reads", tg["next"]))
    if write and size < elem and within == 0 and tg["count"] == 1:
        return ("writes %d of the %d bytes of %s (the other %d keep their old value)"
                % (size, elem, tg["what"], elem - size))
    if not write and size < elem and within == 0 and tg["count"] == 1 and how != "kw":
        return ("reads %d of the %d bytes of %s (write the size, e.g. %s [...], if that is meant)"
                % (size, elem, tg["what"], {1: "byte", 2: "word", 4: "dword"}.get(size, "dword")))
    return None
