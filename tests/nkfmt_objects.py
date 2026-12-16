#!/usr/bin/env python3
"""nkfmt_objects.py SCRATCH - nkfmt must never change what NASM assembles.

Copies every .asm and .inc of the kit (git ls-files) twice into SCRATCH
(orig/ and fmt/), formats every file of fmt/ with tools/nkfmt, then
assembles each .asm in both trees (nasm -f elf64, from the file's own
folder, with the kit's include folders) and compares the objects byte for
byte. A file that does not assemble as it is (should_fail tests, templates
with {{NAME}}) must fail the same way formatted. Also checks that
formatting the formatted files again changes nothing. Prints one line per
problem and a last line "N files, M objects identical, P problems".
"""
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import importlib.machinery
import importlib.util
loader = importlib.machinery.SourceFileLoader("nkfmt", os.path.join(ROOT, "tools", "nkfmt"))
spec = importlib.util.spec_from_loader("nkfmt", loader)
nkfmt = importlib.util.module_from_spec(spec)
loader.exec_module(nkfmt)


def main(scratch):
    files = subprocess.run(["git", "ls-files", "*.asm", "*.inc", "*.bin", "*.dat"], cwd=ROOT,
                           capture_output=True, text=True, check=True).stdout.split()
    files = [f for f in files if os.path.exists(os.path.join(ROOT, f))]
    trees = {t: os.path.join(scratch, t) for t in ("orig", "fmt")}
    for t in trees.values():
        shutil.rmtree(t, ignore_errors=True)
    problems = []
    for f in files:
        src = os.path.join(ROOT, f)
        data = open(src, "rb").read()
        for name, t in trees.items():
            dst = os.path.join(t, f)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            out = data
            if name == "fmt" and f.endswith((".asm", ".inc")):
                text = data.decode("utf-8", "surrogateescape")
                new = nkfmt.format_text(text)
                again = nkfmt.format_text(new)
                if again != new:
                    problems.append("%s: formatting twice changes it again" % f)
                if new.count("\n") != text.count("\n"):
                    problems.append("%s: the number of lines changed" % f)
                out = new.encode("utf-8", "surrogateescape")
            open(dst, "wb").write(out)

    def assemble(tree, f):
        d = os.path.dirname(os.path.join(tree, f)) or tree
        incs = ["-I", os.path.join(tree, "include") + "/", "-I", os.path.join(tree, "lib") + "/",
                "-I", d + "/"]
        for extra in ("../include", "../src", "include", "src"):
            p = os.path.normpath(os.path.join(d, extra))
            if os.path.isdir(p):
                incs += ["-I", p + "/"]
        obj = os.path.join(d, os.path.basename(f) + ".o")
        r = subprocess.run(["nasm", "-f", "elf64"] + incs + ["-o", obj, os.path.basename(f)],
                           cwd=d, capture_output=True)
        data = open(obj, "rb").read() if r.returncode == 0 and os.path.exists(obj) else None
        return r.returncode, data

    asms = [f for f in files if f.endswith(".asm")]

    def one(f):
        rc1, o1 = assemble(trees["orig"], f)
        rc2, o2 = assemble(trees["fmt"], f)
        if (rc1 == 0) != (rc2 == 0):
            return f, "assembles %s before formatting, %s after" % (
                "fine" if rc1 == 0 else "not", "fine" if rc2 == 0 else "not")
        if rc1 == 0 and o1 != o2:
            return f, "the object differs after formatting"
        return f, "same" if rc1 == 0 else "fails"

    same = 0
    with ThreadPoolExecutor(max_workers=3) as ex:
        for f, verdict in ex.map(one, asms):
            if verdict == "same":
                same += 1
            elif verdict != "fails":
                problems.append("%s: %s" % (f, verdict))
    for p in problems:
        print(p)
    print("%d files, %d objects identical, %d problems" % (len(files), same, len(problems)))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
