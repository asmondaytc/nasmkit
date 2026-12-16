#!/usr/bin/env python3
"""bench/run.py - assembly vs C++ vs Python, on the duplicate-file finder
and two micro-benchmarks. Builds everything, makes the data (in /dev/shm,
so the disk is not measured), checks that every program gives exactly the
same answer, then measures. Results: bench/results/RESULTS.md (+ .json).

  python3 bench/run.py [--quick] [--keep-data] [--check]
    --quick      fewer repetitions (for trying it out)
    --keep-data  leave the data in /dev/shm afterwards
    --check      only build everything and check that all versions give the
                 same answers on a small data set (make test does this)

Each run is started with os.posix_spawn and collected with os.wait4, which
gives the kernel's own accounting: user and system CPU time, peak memory
(max RSS), page faults and context switches. Wall time is measured around
it. Every (program, data set) pair gets one warm-up run first; the tables
show the median of the measured runs and the spread (min-max)."""
import json, os, platform, shutil, statistics, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
BUILD = os.path.join(HERE, "build")
DATA = "/dev/shm/nasmkit-bench"
OUTF = "/dev/shm/nasmkit-bench-out.txt"
QUICK = "--quick" in sys.argv
REPS = {"empty": 30 if QUICK else 200, "small": 3 if QUICK else 10,
        "mixed": 3 if QUICK else 10, "large": 2 if QUICK else 5}

def sh(*cmd, **kw):
    return subprocess.run(cmd, check=True, capture_output=True, text=True, **kw).stdout

# ---- building -------------------------------------------------------------------
def build():
    os.makedirs(BUILD, exist_ok=True)
    nk = os.path.join(ROOT, "tools", "nkbuild")
    sh("make", "-s", "-C", ROOT, "lib")
    sh(nk, os.path.join(ROOT, "apps", "dupes"))
    sh(nk, os.path.join(HERE, "asm", "dupes_report"))
    for f in ("hello", "hashspeed", "measure"):
        sh(nk, os.path.join(HERE, "asm", f + ".asm"))
    cxx = ["g++", "-O2", "-std=c++20"]
    for src, libs in (("dupes", ["-lcrypto"]), ("hello", []), ("hashspeed", ["-lcrypto"])):
        sh(*cxx, "-o", os.path.join(BUILD, src + "_cpp"), os.path.join(HERE, "cpp", src + ".cpp"), *libs)
    sh("g++", "-O3", "-march=native", "-std=c++20", "-o", os.path.join(BUILD, "hashspeed_cpp_native"),
       os.path.join(HERE, "cpp", "hashspeed.cpp"), "-lcrypto")
    # static C++ needs the static libraries (libssl-dev, zlib1g-dev,
    # libzstd-dev); without them those variants are left out
    static_libs = ["-lcrypto", "-lz", "-lzstd", "-ldl", "-lpthread"]
    for src in ("dupes", "hello"):
        r = subprocess.run([*cxx, "-static", "-o", os.path.join(BUILD, src + "_cpp_static"),
                            os.path.join(HERE, "cpp", src + ".cpp"), *(static_libs if src == "dupes" else [])],
                           capture_output=True)
        if r.returncode != 0:
            print(f"note: no static C++ {src} (static libraries missing): left out")
            drop_static()

# the report-only build (same scan and match code as apps/dupes), so all
# three versions do exactly the same job
ASM_DUPES = os.path.join(HERE, "asm", "dupes_report", "build", "dupes_report")
ASM_APP = os.path.join(ROOT, "apps", "dupes", "build", "dupes")
PY = shutil.which("python3")
PYD = os.path.join(HERE, "python", "dupes.py")

# the contestants: name, language, command for a folder
CPP_DUPES = os.path.join(BUILD, "dupes_cpp")
DUPES = [
    ("Assembly, xxh64",            "asm",    lambda d: [ASM_DUPES, "-j", "1", "--hash", "xxh64", "-p", d]),
    ("Assembly, SHA-256",          "asm",    lambda d: [ASM_DUPES, "-j", "1", "--hash", "sha256", "-p", d]),
    ("C++ -O2, xxh64",             "cpp",    lambda d: [CPP_DUPES, "--hash", "xxh64", "-p", d]),
    ("C++ -O2, SHA-256 (OpenSSL)", "cpp",    lambda d: [CPP_DUPES, "--hash", "sha256", "-p", d]),
    ("C++ -O2 static, xxh64",      "cpp",    lambda d: [os.path.join(BUILD, "dupes_cpp_static"), "--hash", "xxh64", "-p", d]),
    ("Python, SHA-256 (hashlib)",  "py",     lambda d: [PY, PYD, "--hash", "sha256", "-p", d]),
    ("Python, xxh64 in Python",    "py",     lambda d: [PY, PYD, "--hash", "xxh64", "-p", d]),
    # all cores (one thread or process per CPU)
    ("Assembly, xxh64, all cores", "asm",    lambda d: [ASM_DUPES, "-j", "0", "--hash", "xxh64", "-p", d]),
    ("C++ -O2, xxh64, all cores",  "cpp",    lambda d: [CPP_DUPES, "-j", "0", "--hash", "xxh64", "-p", d]),
    ("Python, SHA-256, threads",   "py",     lambda d: [PY, PYD, "-j", "0", "--hash", "sha256", "-p", d]),
    ("Python, SHA-256, processes", "py",     lambda d: [PY, PYD, "-j", "0", "--processes", "--hash", "sha256", "-p", d]),
    ("Python, xxh64 in Python, threads", "py", lambda d: [PY, PYD, "-j", "0", "--hash", "xxh64", "-p", d]),
]
# pairs for the "all cores" table: (program, one thread, all cores)
PARALLEL = [("Assembly (xxh64)", "Assembly, xxh64", "Assembly, xxh64, all cores"),
            ("C++ -O2 (xxh64)", "C++ -O2, xxh64", "C++ -O2, xxh64, all cores"),
            ("Python, hashlib threads", "Python, SHA-256 (hashlib)", "Python, SHA-256, threads"),
            ("Python, hashlib processes", "Python, SHA-256 (hashlib)", "Python, SHA-256, processes"),
            ("Python, xxh64 in Python, threads", "Python, xxh64 in Python", "Python, xxh64 in Python, threads")]
HELLO = [
    ("Assembly", [os.path.join(HERE, "asm", "build", "hello")]),
    ("C++ -O2 (iostream)", [os.path.join(BUILD, "hello_cpp")]),
    ("C++ -O2 static", [os.path.join(BUILD, "hello_cpp_static")]),
    ("Python", [PY, os.path.join(HERE, "python", "hello.py")]),
]
HASH = [
    ("Assembly", [os.path.join(HERE, "asm", "build", "hashspeed")]),
    ("C++ -O2", [os.path.join(BUILD, "hashspeed_cpp")]),
    ("C++ -O3 -march=native", [os.path.join(BUILD, "hashspeed_cpp_native")]),
    ("Python", [PY, os.path.join(HERE, "python", "hashspeed.py")]),
]

def drop_static():
    """Leave out the static C++ variants (they could not be built)."""
    DUPES[:] = [d for d in DUPES if "static" not in d[0]]
    HELLO[:] = [h for h in HELLO if "static" not in h[0]]

# ---- measuring ------------------------------------------------------------------
MEASURE = os.path.join(HERE, "asm", "build", "measure")
STATS = "/dev/shm/nasmkit-bench-stats.txt"

def run_once(argv):
    """Run argv under bench/asm/measure (a tiny launcher written in
    assembly): wall time from start to exit, and the kernel's rusage."""
    subprocess.run([MEASURE, STATS, OUTF, *argv], check=True)
    wall, user, sys_, rss, flt, ctx, code = map(int, open(STATS).read().split())
    return {"wall": wall / 1e9, "user": user / 1e6, "sys": sys_ / 1e6, "rss_kib": rss,
            "minflt": flt, "ctx": ctx, "exit": code}

def measure(argv, reps):
    run_once(argv)                                   # warm-up (page cache, CPU clocks)
    runs = [run_once(argv) for _ in range(reps)]
    def med(k): return statistics.median(r[k] for r in runs)
    return {"reps": reps, "wall": med("wall"), "wall_min": min(r["wall"] for r in runs),
            "wall_max": max(r["wall"] for r in runs), "user": med("user"), "sys": med("sys"),
            "rss_kib": med("rss_kib"), "minflt": med("minflt"), "ctx": med("ctx"),
            "exit": runs[-1]["exit"]}

def stripped(exe):
    tmp = "/dev/shm/nasmkit-bench-strip"
    shutil.copy(exe, tmp)
    subprocess.run(["strip", "-s", tmp], check=True)
    n = os.path.getsize(tmp)
    os.unlink(tmp)
    return n

def footprint(name, argv):
    exe = argv[0] if argv[0] != PY else argv[1]
    own = os.path.getsize(exe)
    if argv[0] == PY:
        total = int(subprocess.run([PY, PYD, "--footprint"], capture_output=True, text=True).stdout)
        return own, total, "the script; total: python3, its libraries and every module it loaded"
    libs = 0
    out = subprocess.run(["ldd", exe], capture_output=True, text=True).stdout
    for line in out.splitlines():
        if "=>" in line and "/" in line.split("=>")[1]:
            p = line.split("=>")[1].split()[0]
            libs += os.path.getsize(os.path.realpath(p))
        elif line.strip().startswith("/"):
            libs += os.path.getsize(os.path.realpath(line.split()[0]))
    return own, own + libs, "static: nothing else needed" if libs == 0 else "with its shared libraries (ldd)"

# ---- main -----------------------------------------------------------------------
def check():
    """make test: build, small data, all versions must agree, hashes too."""
    global DATA
    build()
    DATA = "/dev/shm/nasmkit-bench-check"
    sh(PY, os.path.join(HERE, "gen_data.py"), DATA, "--small")
    try:
        ref = subprocess.run(DUPES[0][2](os.path.join(DATA, "small")), capture_output=True, check=True).stdout
        for name, lang, cmd in DUPES:
            got = subprocess.run(cmd(os.path.join(DATA, "small")), capture_output=True, check=True).stdout
            if got != ref:
                sys.exit(f"MISMATCH: {name}")
        run_once([os.path.join(HERE, "asm", "build", "hello")])
        if open(OUTF).read() != "hello\n":
            sys.exit("measure: wrong output")
    finally:
        shutil.rmtree(DATA, ignore_errors=True)
        for f in (OUTF, STATS):
            if os.path.exists(f):
                os.unlink(f)
    print(f"bench: {len(DUPES)} versions agree ({ref.count(b'\n')} lines)")

def main():
    if "--check" in sys.argv:
        return check()
    t_start = time.time()
    print("building ..."); build()
    if not os.path.isdir(os.path.join(DATA, "mixed")):
        print("making the data ..."); sh(PY, os.path.join(HERE, "gen_data.py"), DATA)
    res = {"machine": {}, "dupes": {}, "hello": {}, "hash": {}, "size": {}}
    m = res["machine"]
    m["cpu"] = next(l.split(":", 1)[1].strip() for l in open("/proc/cpuinfo") if l.startswith("model name"))
    m["kernel"] = platform.release()
    m["nasm"] = sh("nasm", "-v").strip()
    m["gcc"] = sh("g++", "--version").splitlines()[0]
    m["python"] = platform.python_version()
    m["openssl"] = sh("openssl", "version").strip() if shutil.which("openssl") else "?"

    # 1. correctness first: every program must print exactly what assembly prints
    print("checking that all programs agree ...")
    for ds in ("small", "mixed", "large"):
        subprocess.run(DUPES[0][2](os.path.join(DATA, ds)), stdout=open(OUTF + ".ref", "w"), check=True)
        ref = open(OUTF + ".ref", "rb").read()
        for name, lang, cmd in DUPES:
            if "xxh64 in Python" in name and ds != "small":
                continue                             # minutes per run: checked on small only
            got = subprocess.run(cmd(os.path.join(DATA, ds)), capture_output=True, check=True).stdout
            if got != ref:
                sys.exit(f"MISMATCH: {name} on {ds}")
        res["dupes"].setdefault("groups", {})[ds] = ref.count(b"\n")
    print("  all agree")

    # 2. the duplicate finder on each data set
    for ds in ("empty", "small", "mixed", "large"):
        for name, lang, cmd in DUPES:
            argv = cmd(os.path.join(DATA, ds))
            reps = REPS[ds]
            if "xxh64 in Python" in name:
                if ds in ("mixed", "large"):
                    res["dupes"].setdefault(ds, {})[name] = {"skipped": True}
                    continue
                reps = min(reps, 3)
            print(f"  dupes {ds:5}  {name} x{reps}")
            res["dupes"].setdefault(ds, {})[name] = measure(argv, reps)

    # 3. starting up
    for name, argv in HELLO:
        print(f"  hello  {name}")
        res["hello"][name] = measure(argv, REPS["empty"])

    # 4. hashing 1 GiB in memory (best of 3)
    for name, argv in HASH:
        print(f"  hash   {name}")
        best, hashes = {}, {}
        for _ in range(1 if QUICK else 3):
            out = subprocess.run(argv, capture_output=True, text=True, check=True).stdout
            for line in out.splitlines():
                k, h, *rate = line.split()
                hashes[k] = h
                if rate and rate[0] != "-" or k != "xxh64_16M" and rate:
                    v = rate[0]
                    best[k] = max(best.get(k, 0), int(v)) if v != "-" else best.get(k, 0)
            if "xxh64" in out and " - " in out:     # Python: xxh64 rate is in the "-" line
                for line in out.splitlines():
                    if line.startswith("xxh64 -"):
                        best["xxh64"] = max(best.get("xxh64", 0), int(line.split()[2]))
        res["hash"][name] = {"rates": best, "hashes": hashes}
    hs = {n: r["hashes"] for n, r in res["hash"].items()}
    agree = len({h["xxh64_16M"] for h in hs.values()}) == 1 and len({h["sha256"] for h in hs.values()}) == 1
    res["hash_agree"] = agree

    # 5. sizes
    for name, lang, cmd in DUPES:
        if "SHA-256" in name and "Assembly" not in name:
            continue
        key = name.split(",")[0]
        own, total, note = footprint(name, cmd(DATA))
        exe = cmd(DATA)[0]
        strip_n = stripped(exe) if exe != PY else own
        res["size"][key] = {"own": own, "stripped": strip_n, "total": total, "note": note}
    res["size"]["Assembly: the whole app (also -D/-L/-i, crash reports)"] = {
        "own": os.path.getsize(ASM_APP), "stripped": stripped(ASM_APP),
        "total": os.path.getsize(ASM_APP), "note": "for comparison; not the program measured"}
    res["seconds"] = round(time.time() - t_start)
    os.makedirs(os.path.join(HERE, "results"), exist_ok=True)
    json.dump(res, open(os.path.join(HERE, "results", "results.json"), "w"), indent=1)
    report(res)
    if "--keep-data" not in sys.argv:
        shutil.rmtree(DATA, ignore_errors=True)
    for f in (OUTF, OUTF + ".ref", STATS):
        if os.path.exists(f):
            os.unlink(f)

# ---- the report -------------------------------------------------------------------
def fmt_mem(kib):
    return "under 0.3 MiB" if kib == 0 else f"{kib / 1024:.1f} MiB"

def fmt_t(s):
    return f"{s * 1e3:.2f} ms" if s < 1 else f"{s:.2f} s"

def report(r):
    L = []
    m = r["machine"]
    L += ["# nasmkit benchmark: assembly vs C++ vs Python", "",
          f"{m['cpu']}, Linux {m['kernel']}; {m['nasm']}; {m['gcc']}; Python {m['python']}; {m['openssl']}.",
          "Data in /dev/shm (RAM), so the disk is not measured. Median of the measured runs after one warm-up run; "
          "the range is the fastest and slowest run. Every program's output was checked to be identical to the "
          "assembly version's before timing. Each process is started and measured by bench/asm/measure, a tiny "
          "launcher in assembly, with the kernel's own accounting (wait4): CPU times, peak memory (max RSS; the "
          "kernel counts it in steps of 64 pages, so very small programs show as under 0.3 MiB), minor page faults. "
          "CPU instruction counts were not available (perf_event_paranoid = 3 on this machine).", ""]
    L += ["## The duplicate finder", ""]
    descr = {"empty": "an empty folder: starting up and exiting",
             "small": "40,000 files of 0-8 KiB (cost per file)",
             "mixed": "8,000 files, 693 MiB, realistic sizes",
             "large": "24 files of 64 MiB, all hashed in full (throughput)"}
    for ds in ("empty", "small", "mixed", "large"):
        rows = r["dupes"][ds]
        base = rows["Assembly, xxh64"]["wall"]
        g = r["dupes"].get("groups", {}).get(ds)
        L += [f"### {ds}: {descr[ds]}" + (f" ({g} duplicate files found)" if g else ""), "",
              "| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |",
              "|---|---|---|---|---|---|---|"]
        for name, v in rows.items():
            if v.get("skipped"):
                L.append(f"| {name} | not run (minutes per run; see the hash speed) | | | | | |")
                continue
            L.append(f"| {name} | {fmt_t(v['wall'])} ({fmt_t(v['wall_min'])}-{fmt_t(v['wall_max'])}) | "
                     f"{v['wall'] / base:.1f}x | {fmt_t(v['user'])} | {fmt_t(v['sys'])} | "
                     f"{fmt_mem(v['rss_kib'])} | {int(v['minflt'])} |")
        L.append("")
    L += ["## Using all cores", "",
          f"One thread or process per CPU ({os.cpu_count()} here: 6 cores with 2 threads each), against the same "
          "program on one thread. The answers are the same; only the time changes.", "",
          "| Program | Data | 1 thread | All cores | Faster |", "|---|---|---|---|---|"]
    for label, one, many in PARALLEL:
        for ds in ("small", "mixed", "large"):
            a = r["dupes"][ds].get(one, {}); b = r["dupes"][ds].get(many, {})
            if not a or not b or a.get("skipped") or b.get("skipped"):
                continue
            L.append(f"| {label} | {ds} | {fmt_t(a['wall'])} | {fmt_t(b['wall'])} | {a['wall'] / b['wall']:.1f}x |")
    L.append("")
    L += ["## Starting up: print one line and exit", "",
          "| Program | Wall time | User CPU | System CPU | Peak memory |", "|---|---|---|---|---|"]
    for name, v in r["hello"].items():
        L.append(f"| {name} | {fmt_t(v['wall'])} | {fmt_t(v['user'])} | {fmt_t(v['sys'])} | {fmt_mem(v['rss_kib'])} |")
    L += ["", "Measured by bench/asm/measure: from just before the process is created to just after it has exited.", ""]
    L += ["## Hashing 1 GiB in memory", "",
          "| Program | xxh64 | SHA-256 |", "|---|---|---|"]
    for name, v in r["hash"].items():
        x = v["rates"].get("xxh64", 0); s = v["rates"].get("sha256", 0)
        xn = f"{x / 1000:.2f} GB/s" + (" (plain Python, measured on 16 MiB)" if name == "Python" else "")
        sn = f"{s / 1000:.2f} GB/s" + (" (hashlib: C code)" if name == "Python" else "")
        L.append(f"| {name} | {xn} | {sn} |")
    L += ["", f"All three computed the same hashes: {'yes' if r['hash_agree'] else 'NO'}.", ""]
    L += ["## Size on disk", "", "| Program | The program file | Stripped (no symbols or debug info) | Everything it needs to run |", "|---|---|---|---|"]
    for name, v in r["size"].items():
        L.append(f"| {name} | {v['own'] / 1024:.1f} KiB | {v['stripped'] / 1024:.1f} KiB | {v['total'] / 1024 / 1024:.2f} MiB ({v['note']}) |")
    L += ["", f"The whole benchmark took {r['seconds']} s."]
    text = "\n".join(L) + "\n"
    open(os.path.join(HERE, "results", "RESULTS.md"), "w").write(text)
    print(); print(text)

if __name__ == "__main__":
    main()
