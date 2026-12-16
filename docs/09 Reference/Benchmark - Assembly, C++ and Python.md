---
tags: [reference, benchmark]
---
# Benchmark - Assembly, C++ and Python

The same program, the duplicate finder of [[Application - dupes]] in its report mode, written three times: in assembly with nasmkit, in idiomatic C++20, and in idiomatic Python, plus two micro-benchmarks (starting up, and hashing 1 GiB in memory). All three versions use the same algorithm (size, then a hash of the first 4 KiB, then of the whole file, then a byte-by-byte comparison) and must print exactly the same output, which `bench/run.py` checks before it times anything.

`make bench` runs it in about two minutes; the full tables are written to `bench/results/RESULTS.md`. The numbers below are from an AMD Ryzen 5 5600X, Linux 7.3, NASM 3.01, g++ 16.2, Python 3.14, OpenSSL 3.6.

## The short version

| | Assembly | C++ (-O2) | Python |
|---|---|---|---|
| **Program size** (stripped) | **32.5 KiB**, nothing else needed | 50.5 KiB + 13.6 MiB of shared libraries (9.1 MiB static) | 6.8 KiB script + 22.2 MiB interpreter and modules |
| **Start, print, exit** | **0.15 ms** | 0.89 ms (static: 0.36 ms) | 9.7 ms |
| **dupes on an empty folder** | **0.29 ms**, 2.0 MiB | 1.48 ms, 7.9 MiB | 13.2 ms, 18.7 MiB |
| **40,000 small files** | **264 ms** | 294 ms (static 321 ms) | 530 ms (hashlib) / 4.7 s (pure Python hash) |
| **8,000 files, 693 MiB** | **108 ms**, **3.8 MiB** | 116 ms, 9.1 MiB | 272 ms, 23.0 MiB |
| **24 × 64 MiB** | 285 ms, **2.1 MiB** | 274 ms, 8.2 MiB | 918 ms (SHA-256), 18.9 MiB |
| **All 12 threads, 40,000 small files** | **69 ms** | 120 ms | 1.49 s (hashlib threads) |
| **All 12 threads, 24 × 64 MiB** | **91 ms** | 92 ms | 214 ms (hashlib threads) |
| **xxh64, 1 GiB in memory** | **17.1 GB/s** | 12.6 GB/s (also with -O3 -march=native) | 0.03 GB/s in pure Python |
| **SHA-256, 1 GiB** | 2.29 GB/s | 2.29 GB/s (OpenSSL) | 2.30 GB/s (hashlib = OpenSSL) |

## What it shows

**Size and starting up are where assembly wins by far.** The assembly program is a 32 KiB file that needs nothing else; it starts, prints and exits in 0.16 ms, about 5 times faster than dynamically linked C++ (which has to load and relocate libstdc++, libcrypto and libc first) and 65 times faster than Python (which starts an interpreter and imports modules). A static C++ build starts fast too (0.39 ms) but is 9 MiB, because it carries OpenSSL and the C++ library inside. For tools that run often and briefly (a shell prompt helper, a build step run thousands of times, a hook), that difference is everything.

**For real work, assembly and C++ are even.** On 693 MiB of files 108 against 116 ms, on 1.5 GiB 285 against 274 ms. The time is not in either program: about two thirds of it is *system* time, the kernel copying file data from its cache into the program's buffer. The program's own share (user time, about 100-120 ms for 1.5 GiB) is close in both.

**Assembly's hash loop really is faster.** In memory, nasmkit's xxh64 runs at 17.1 GB/s against 12.6 GB/s for the same algorithm compiled by g++ at -O2, -O3 or -O3 -march=native alike: the assembly version handles two 32-byte blocks per loop pass, so the CPU can overlap more independent multiplications. It shows only when hashing is the bottleneck, not when the kernel's copying is.

**Many small files: assembly is ahead** (264 ms against 294 ms, 321 ms for static C++), after a library fix this benchmark pointed at. The first run had C++ ahead (275 against 293 ms, with twice the page faults). The cause was not assembly but [[vec_sort]]: a merge sort that moved whole 104-byte items in every pass, one call per item, through a temporary copy of the array on fresh pages each time. It now sorts 8-byte pointers and moves each item about once, and keeps its scratch memory between calls: the five sorts of 40,000 items went from 42 ms to 23 ms (as fast as C's `qsort`), page faults from 5,397 to 2,513, peak memory from 14.3 to 11.2 MiB. [[vec_sort_unstable]] (an in-place introsort) was added at the same time. The lesson: a benchmark against another language measures the libraries as much as the language.

**Memory: assembly uses the least.** 2.1 MiB for the large files against 8.2 MiB for C++ (dynamic; the libraries' pages count too) and 18.9 MiB for Python.

**Using all cores** (`-j 0`: [[thread.inc]] in assembly, `std::thread` in C++, `concurrent.futures` in Python; 6 cores with 2 threads each):

| | 40,000 small files | 693 MiB mixed | 24 × 64 MiB |
|---|---|---|---|
| Assembly, 1 thread → 12 | 255 → 69 ms (3.7×) | 106 → 35 ms (3.0×) | 315 → 91 ms (3.5×) |
| C++, 1 thread → 12 | 291 → 120 ms (2.4×) | 114 → 63 ms (1.8×) | 307 → 92 ms (3.4×) |
| Python hashlib, 1 → 12 threads | 530 → 1499 ms (0.35×) | 272 → 345 ms (0.8×) | 918 → 212 ms (4.3×) |
| Python hashlib, 1 → 12 processes | 530 → 443 ms (1.2×) | 272 → 313 ms (0.9×) | 918 → 312 ms (2.9×) |
| Python, xxh64 in Python, 1 → 12 threads | 4.7 → 6.7 s (0.7×) | | |

On large files assembly and C++ scale the same way and stay level: there the six cores' shared memory bandwidth for copying file data is the limit. On many small files the assembly version pulls ahead (69 against 120 ms) because it also walks the folders on all cores ([[dir_walk_parallel]]): reading folders and `fstatat` on 40,000 files is a large part of the work, and the C++ version, like most programs, walks them on one thread. (These are the numbers of a later run than the one-thread tables above, so the one-thread times differ a little.) Python shows its two ways to use cores: threads only help where its C code (hashlib, reading files) lets go of the interpreter lock, which is on large files; on many small files they make it *three times slower*, because the threads mostly wait for the lock and switch. Processes avoid the lock but pay to start a dozen Python interpreters and to send every task and result through a pipe, which eats most of the gain on small work. With the hash written in Python, threads cannot help at all.

**Python is fast exactly where it is not Python.** Its SHA-256 runs at the same 2.29 GB/s as assembly and C++, because `hashlib` *is* OpenSSL, the same code C++ calls. Written in Python itself, the same xxh64 runs at 0.03 GB/s, about 520 times slower than assembly. The Python version of dupes is 2-3 times slower than the others with hashlib (the per-file work is Python code), and 16 times slower with the pure-Python hash. Its start-up alone (9.7 ms) is longer than assembly's whole run on an empty folder.

**SHA-256 ties everywhere** because all three use the CPU's SHA instructions (SHA-NI): nasmkit's own code, and OpenSSL in C++ and Python.

## How it is measured
- **Data in RAM** (`/dev/shm`), built by `bench/gen_data.py` from a fixed seed, so the disk does not decide. Three sets: 40,000 files of 0-8 KiB (the cost per file), 8,000 files of realistic sizes, 693 MiB (a mix), 24 files of 64 MiB that must all be hashed in full (throughput); plus an empty folder (starting up).
- **The same answer first**: every version's output is compared with the assembly version's on every data set (the pure-Python hash only on the small set; minutes per run elsewhere), and all three hash programs must compute the same hashes.
- **Each run is started by `bench/asm/measure`**, a 100-line launcher in assembly that starts the program, waits for it with `wait4` and records the kernel's accounting: wall time, user and system CPU, peak memory, page faults. A small launcher matters: Linux counts a child's peak memory from the process that started it, so a Python harness would add its own 20 MiB to every result.
- **One warm-up run**, then 10 runs per case (5 for the large files, 200 for starting up); the tables show the median and the range.
- **Fair builds**: C++ at -O2 (also -O3 -march=native for the hash speed: no difference), dynamic and static; Python 3.14 as installed. The assembly version is the report-only build of dupes (`bench/asm/dupes_report`: the same scanning and matching code as the app, with a minimal main).
- **Not measured**: CPU instruction counts. They need `perf_event_open`, which this machine allows only to root (`kernel.perf_event_paranoid = 3`); with `sudo sysctl kernel.perf_event_paranoid=1` they could be added.

## Files
```text
bench/
  run.py              builds, makes the data, checks, measures, writes the report
  gen_data.py         the data sets
  asm/dupes_report/   the assembly version (report mode only)
  asm/hello.asm, asm/hashspeed.asm, asm/measure.asm
  cpp/dupes.cpp, cpp/hello.cpp, cpp/hashspeed.cpp
  python/dupes.py, python/hello.py, python/hashspeed.py
  results/RESULTS.md  the last full run (results.json: the raw numbers)
```
`python3 bench/run.py --quick` takes one minute; `--check` only builds and compares the answers (part of [[Running the Tests]]).

## See also
- [[Application - dupes]], [[hash.inc]], [[vec_sort]], [[heap.inc]], [[thread.inc]], [[Recipe - Use All CPU Cores]]
- [[Application - seek]]: a second benchmark, against GNU grep and ripgrep
- [[Building with nkbuild#Static linking: programs to give away]]
