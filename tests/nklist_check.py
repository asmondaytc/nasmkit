#!/usr/bin/env python3
"""nklist_check.py FILE.asm... - tools/nklist against objdump.

For each file: nklist --tsv -o OBJ FILE, then
  * every section's bytes as nklist gives them (all R records put at their
    offsets) must be the section's contents in the object file (objcopy);
    bytes the linker fills in (??) must be zero there;
  * every instruction line in a code section must start where objdump -d
    starts an instruction, and cover whole instructions with the same bytes;
  * the S records' sizes add up to each section's size.
Prints one line per file and "N files, M instructions, 0 wrong" at the end.
"""
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NKLIST = os.environ.get("NKLIST") or os.path.join(ROOT, "tools", "nklist")   # (a broken copy, for the test of this test)
DATA = re.compile(r"^(?:[\w.$@?]+:?\s+)?(?:times\s+\S+\s+)?(?:d[bwdqtoyz]|incbin)\b", re.I)


def sections_of(obj):
    """name -> (size, has_contents, is_code) from objdump -h"""
    out = subprocess.run(["objdump", "-h", "-w", obj], stdout=subprocess.PIPE, universal_newlines=True).stdout
    res = {}
    for line in out.splitlines():
        m = re.match(r"^\s*\d+\s+(\S+)\s+([0-9a-f]+)\s+\S+\s+\S+\s+\S+\s+\S+\s+(.*)$", line)
        if m and not m.group(1).startswith(".debug"):
            flags = m.group(3)
            res[m.group(1)] = (int(m.group(2), 16), "CONTENTS" in flags, "CODE" in flags)
    return res


def contents(obj, sec):
    with tempfile.NamedTemporaryFile() as t:
        subprocess.run(["objcopy", "-O", "binary", "--only-section=" + sec, obj, t.name], check=True)
        return open(t.name, "rb").read()


def disassembly(obj):
    """section -> {offset: bytes} for every instruction objdump finds"""
    out = subprocess.run(["objdump", "-d", "-w", "--insn-width=16", obj],
                         stdout=subprocess.PIPE, universal_newlines=True).stdout
    res, sec = {}, None
    for line in out.splitlines():
        m = re.match(r"^Disassembly of section (\S+):", line)
        if m:
            sec = m.group(1); res[sec] = {}; continue
        m = re.match(r"^\s*([0-9a-f]+):\t([0-9a-f ]+?)\s*(\t|$)", line)
        if m and sec:
            res[sec][int(m.group(1), 16)] = bytes.fromhex(m.group(2).replace(" ", ""))
    return res


def check(path):
    problems = []
    with tempfile.TemporaryDirectory() as tmp:
        obj = os.path.join(tmp, "x.o")
        p = subprocess.run([sys.executable, "-I", NKLIST, "--tsv", "-o", obj, path],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
        if p.returncode != 0:
            return 0, ["nklist failed: " + p.stdout[-300:]]
        secs = sections_of(obj)
        insns = disassembly(obj)
        rows, totals = [], {}
        for line in p.stdout.splitlines():
            f = line.split("\t")
            if f[0] == "R" and f[4] != "-" and f[3] in secs:
                rows.append((int(f[1]), f[3], int(f[4], 16), int(f[5]), f[6], f[7]))
            elif f[0] == "S":
                totals[f[3]] = totals.get(f[3], 0) + int(f[5])
                for o in ([] if f[6] == "-" else f[6].split(",")):
                    s, n = o.rsplit(":", 1)
                    totals[s] = totals.get(s, 0) + int(n)
        n_insn = 0
        for sec, (size, has, code) in secs.items():
            if totals.get(sec, 0) != size and size:
                problems.append("%s: lines add up to %d bytes, the section has %d" % (sec, totals.get(sec, 0), size))
            if not has:
                continue
            real = contents(obj, sec)
            have = bytearray(len(real)); known = [False] * len(real)
            for num, s, off, n, hx, text in rows:
                if s != sec or hx == "-":
                    continue
                data = [None if hx[i:i + 2] == "??" else int(hx[i:i + 2], 16) for i in range(0, len(hx), 2)]
                if len(data) < n:
                    continue                        # (very long data lines are cut)
                for i, b in enumerate(data):
                    if off + i >= len(real):
                        problems.append("line %d: bytes past the end of %s" % (num, sec)); break
                    want = 0 if b is None else b
                    if real[off + i] != want:
                        problems.append("line %d: %s+%X is %02X in the object, nklist says %s"
                                        % (num, sec, off + i, real[off + i], hx[2 * i:2 * i + 2]))
                        break
                    known[off + i] = True
                if code and not DATA.match(text):
                    n_insn += 1
                    pos, at = off, insns.get(sec, {})
                    while pos < off + n:
                        if pos not in at:
                            problems.append("line %d: `%s` at %s+%X: objdump has no instruction starting at %X"
                                            % (num, text, sec, off, pos)); break
                        pos += len(at[pos])
                    if pos != off + n and pos in at:
                        problems.append("line %d: `%s` ends inside an instruction" % (num, text))
            missing = [i for i, k in enumerate(known) if not k]
            if missing:
                problems.append("%s: %d bytes from no line (first at %X)" % (sec, len(missing), missing[0]))
        return n_insn, problems


def main(files):
    total, wrong = 0, 0
    for f in files:
        n, probs = check(f)
        total += n
        wrong += len(probs)
        print("%s: %d instruction lines%s" % (f, n, "" if not probs else ", %d wrong" % len(probs)))
        for p in probs[:10]:
            print("   " + p)
    print("%d files, %d instructions, %d wrong" % (len(files), total, wrong))
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
