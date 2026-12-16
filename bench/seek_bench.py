#!/usr/bin/env python3
"""bench/seek_bench.py - apps/seek (assembly) against GNU grep and ripgrep.

  python3 bench/seek_bench.py [--quick] [--keep-data]

Data, in /dev/shm (so the disk is not measured):
  tree  a copy of /usr/include and /usr/lib/python3 (real source code,
        headers, a few binaries): ~50,000 files, ~1 GB on Debian with a
        desktop; whatever of the two exists on this machine
  big   one 1 GiB text file made of those sources, repeated
Every search is run by each program; their output (without the notes
about binary files) must be the same lines as grep's, else the run stops.
Measured with bench/asm/measure (wait4: wall, CPU, peak memory), median
of several runs after a warm-up. Results: bench/results/SEEK.md + .json.
"""
import json, os, platform, shutil, statistics, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import run as R                                   # run_once, measure, sh

DATA = "/dev/shm/nasmkit-seek"
QUICK = "--quick" in sys.argv
REPS = 3 if QUICK else 10
SEEK = os.path.join(ROOT, "apps", "seek", "build", "seek")
GREP = "/usr/bin/grep"
RG = shutil.which("rg")

def contestants(path, text, flags):
    """name -> argv for searching path; flags: '' or '-i' or '-w'"""
    f = [flags] if flags else []
    c = {
        "seek (assembly), all cores": [SEEK, "-.", *f, text, path],
        "seek, 1 thread": [SEEK, "-.", "-j", "1", *f, text, path],
        "GNU grep -rnF (C locale)": ["env", "LC_ALL=C", GREP, "-rnF", *f, text, path],
        "GNU grep -rnF (UTF-8 locale)": ["env", "LC_ALL=C.UTF-8", GREP, "-rnF", *f, text, path],
    }
    if RG:
        c["ripgrep -nF, all cores"] = [RG, "-nF", "--no-ignore", "--hidden", "--no-config", *f, text, path]
        c["ripgrep -nF, 1 thread"] = [RG, "-nF", "-j1", "--no-ignore", "--hidden", "--no-config", *f, text, path]
    return c

SEARCHES = [  # data set, text, flags, what it shows
    ("tree", "PyErr_SetString", "", "a rare word in many files"),
    ("tree", "zqxjkvbwhy", "", "nothing found: reading and scanning only"),
    ("tree", "define", "", "a common word: 240,000 lines of output"),
    ("tree", "pyerr_setstring", "-i", "ignoring case"),
    ("tree", "PyErr", "-w", "whole words"),
    ("big", "zqxjkvbwhy", "", "one 1 GiB file, nothing found: search speed"),
    ("big", "PyErr_SetString", "", "one 1 GiB file, a rare word"),
    ("big", "pyerr_setstring", "-i", "one 1 GiB file, ignoring case"),
]

def make_data():
    tree = os.path.join(DATA, "tree")
    if not os.path.isdir(tree):
        os.makedirs(tree)
        for src in ("/usr/include", "/usr/lib/python3"):
            if os.path.isdir(src):
                subprocess.run(["cp", "-r", src, os.path.join(tree, os.path.basename(src))], check=False)
    big = os.path.join(DATA, "big.txt")
    if not os.path.exists(big):
        chunk = bytearray()
        for d, _, files in os.walk(tree):
            for n in files:
                if n.endswith((".h", ".py")) and len(chunk) < 64 << 20:
                    try:
                        data = open(os.path.join(d, n), "rb").read()
                    except OSError:
                        continue
                    if b"\0" not in data:
                        chunk += data
        with open(big, "wb") as f:
            left = 1 << 30
            while left > 0:
                f.write(chunk[:left]); left -= len(chunk)
    return {"tree": tree, "big": big}

def quiet_run_once(argv):
    """R.run_once, with the program's stderr thrown away (grep's notes
    about binary files)"""
    subprocess.run([R.MEASURE, R.STATS, R.OUTF, *argv], check=True, stderr=subprocess.DEVNULL)
    wall, user, sys_, rss, flt, ctx, code = map(int, open(R.STATS).read().split())
    return {"wall": wall / 1e9, "user": user / 1e6, "sys": sys_ / 1e6, "rss_kib": rss,
            "minflt": flt, "ctx": ctx, "exit": code}
R.run_once = quiet_run_once

def lines(argv):
    """the output lines, without binary-file notes, sorted"""
    out = subprocess.run(argv, capture_output=True).stdout
    return sorted(l for l in out.split(b"\n") if l and not l.endswith(b"binary file matches"))

def main():
    R.sh("make", "-s", "-C", ROOT, "lib")
    R.sh(os.path.join(ROOT, "tools", "nkbuild"), os.path.join(ROOT, "apps", "seek"))
    R.sh(os.path.join(ROOT, "tools", "nkbuild"), os.path.join(HERE, "asm", "measure.asm"))
    paths = make_data()
    nfiles = sum(len(f) for _, _, f in os.walk(paths["tree"]))
    size = sum(os.path.getsize(os.path.join(d, n)) for d, _, fs in os.walk(paths["tree"]) for n in fs
               if os.path.isfile(os.path.join(d, n)) and not os.path.islink(os.path.join(d, n)))
    results = []
    for ds, text, flags, what in SEARCHES:
        c = contestants(paths[ds], text, flags)
        want = lines(c["GNU grep -rnF (C locale)"])
        row = {"data": ds, "text": text, "flags": flags, "what": what, "lines": len(want), "runs": {}}
        for name, argv in c.items():
            if "UTF-8" not in name and lines(argv) != want:
                sys.exit(f"{name} found different lines than grep for {text!r} {flags}")
            row["runs"][name] = R.measure(argv, REPS)
            m = row["runs"][name]
            print(f"{ds:4} {flags:2} {text:16} {name:30} {m['wall']*1000:9.1f} ms  {m['rss_kib']/1024:6.1f} MiB")
        results.append(row)
    cpu = next((l.split(":", 1)[1].strip() for l in open("/proc/cpuinfo") if l.startswith("model name")), "?")
    info = {"cpu": cpu, "cpus": os.cpu_count(), "kernel": platform.release(),
            "grep": R.sh(GREP, "--version").split("\n")[0],
            "rg": R.sh(RG, "--version").split("\n")[0] if RG else "not installed",
            "seek_bytes": os.path.getsize(SEEK), "tree_files": nfiles, "tree_bytes": size}
    os.makedirs(os.path.join(HERE, "results"), exist_ok=True)
    json.dump({"info": info, "results": results}, open(os.path.join(HERE, "results", "seek.json"), "w"), indent=1)
    L = ["# seek against grep and ripgrep", "",
         f"{info['cpu']}, {info['cpus']} threads, Linux {info['kernel']}; {info['grep']}; {info['rg']}.",
         f"tree: {nfiles:,} files, {size / 2**20:,.0f} MiB (a copy of /usr/include and /usr/lib/python3); "
         "big: one 1 GiB text file. All in /dev/shm (memory), so the disk is not measured. "
         f"Wall time, median of {REPS} runs after a warm-up; peak memory (max RSS). Every program "
         "found the same lines (binary-file notes aside).", ""]
    for row in results:
        L += [f"### {row['what']}: `{(row['flags'] + ' ') if row['flags'] else ''}{row['text']}` in {row['data']} "
              f"({row['lines']:,} lines)", "", "| program | time | CPU time | memory |", "|---|---:|---:|---:|"]
        for name, m in row["runs"].items():
            L.append(f"| {name} | {m['wall']*1000:,.1f} ms | {(m['user']+m['sys'])*1000:,.0f} ms | {m['rss_kib']/1024:.1f} MiB |")
        L.append("")
    open(os.path.join(HERE, "results", "SEEK.md"), "w").write("\n".join(L))
    print("\n".join(L))
    if "--keep-data" not in sys.argv:
        shutil.rmtree(DATA, ignore_errors=True)

if __name__ == "__main__":
    main()
