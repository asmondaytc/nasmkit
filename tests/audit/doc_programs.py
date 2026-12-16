#!/usr/bin/env python3
"""doc_programs.py OUTDIR - extract every complete program (a ```nasm block
that defines _start: / main: / proc main / cfunc main) from docs/ and build it.
A block can opt out with an HTML comment on the line before it:
    <!-- doccheck: skip REASON -->   (e.g. it needs a data file)
    <!-- doccheck: fails -->         (it demonstrates an assembly error)
A block followed by a ```text block showing "error:" or "fatal:" must fail
(it demonstrates an error); every other block must build."""
import pathlib, re, subprocess, sys, hashlib
root = pathlib.Path(__file__).resolve().parents[2]
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
nkbuild = root / "tools" / "nkbuild"
blocks = []
for note in sorted((root / "docs").rglob("*.md")):
    text = note.read_text(encoding="utf-8")
    for m in re.finditer(r"```nasm\n(.*?)```(\s*```text\n(.*?)```)?", text, re.S):
        code, shown = m.group(1), m.group(3) or ""
        # a complete program defines its entry point
        if not re.search(r"^\s*(_start:|main:|proc\s+main\b|cfunc\s+main\b)", code, re.M):
            continue
        # <!-- doccheck: skip REASON --> just before the block opts out
        before = text[:m.start()].rstrip().splitlines()[-1:] or [""]
        if "doccheck: skip" in before[0]:
            continue
        if "doccheck: fails" in before[0]:
            shown = "error: (the note says this must fail)"
        if "%include" not in code and "section" not in code:
            continue
        line = text[:m.start()].count("\n") + 1
        blocks.append((note.relative_to(root / "docs"), line, code, shown))
import concurrent.futures, os

def build(item):
    i, (note, line, code, shown) = item
    h = hashlib.md5(code.encode()).hexdigest()[:8]
    d = out / f"p{i:04d}_{h}"; d.mkdir(exist_ok=True)
    src = d / "prog.asm"
    src.write_text(code)
    # data files a program may read (sample.txt etc.) are not needed to build
    return subprocess.run([str(nkbuild), "-f", str(src)], capture_output=True, text=True, timeout=120)

# the library is built once first, so the parallel builds only read it
subprocess.run(["make", "-s", "-C", str(root), "lib"], check=True)
with concurrent.futures.ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as pool:
    results = list(pool.map(build, enumerate(blocks)))

ok = bad = expected_fail = 0
problems = []
for (note, line, code, shown), r in zip(blocks, results):
    built = r.returncode == 0
    wants_error = bool(re.search(r"\b(error|fatal):", shown)) and "built:" not in shown
    if wants_error:
        if built:
            bad += 1; problems.append(f"{note}:{line}: shows an error but builds")
        else:
            expected_fail += 1
    elif built:
        ok += 1
    else:
        bad += 1
        msg = [l for l in (r.stdout + r.stderr).splitlines() if "error" in l or "fatal" in l][:2]
        problems.append(f"{note}:{line}: does not build: " + " | ".join(x.split("prog.asm")[-1] for x in msg))
print(f"doc programs: {len(blocks)} found, {ok} build, {expected_fail} fail as the note shows, {bad} problems")
for p in problems: print("  " + p)
sys.exit(1 if bad else 0)
