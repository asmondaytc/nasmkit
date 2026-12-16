# nasmkit benchmark: assembly vs C++ vs Python

AMD Ryzen 5 5600X 6-Core Processor, Linux 7.3.6+deb14-amd64; NASM version 3.01; g++ (Debian 16.2.0-8) 16.2.0; Python 3.14.11; OpenSSL 3.6.5 29 Sep 2026 (Library: OpenSSL 3.6.5 29 Sep 2026).
Data in /dev/shm (RAM), so the disk is not measured. Median of the measured runs after one warm-up run; the range is the fastest and slowest run. Every program's output was checked to be identical to the assembly version's before timing. Each process is started and measured by bench/asm/measure, a tiny launcher in assembly, with the kernel's own accounting (wait4): CPU times, peak memory (max RSS; the kernel counts it in steps of 64 pages, so very small programs show as under 0.3 MiB), minor page faults. CPU instruction counts were not available (perf_event_paranoid = 3 on this machine).

## The duplicate finder

### empty: an empty folder: starting up and exiting

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 0.30 ms (0.26 ms-0.44 ms) | 1.0x | 0.28 ms | 0.00 ms | 2.0 MiB | 11 |
| Assembly, SHA-256 | 0.30 ms (0.26 ms-0.38 ms) | 1.0x | 0.28 ms | 0.00 ms | 2.0 MiB | 11 |
| C++ -O2, xxh64 | 1.46 ms (1.22 ms-1.81 ms) | 4.9x | 1.43 ms | 0.00 ms | 7.9 MiB | 301 |
| C++ -O2, SHA-256 (OpenSSL) | 1.45 ms (1.30 ms-1.64 ms) | 4.8x | 1.42 ms | 0.00 ms | 7.9 MiB | 301 |
| C++ -O2 static, xxh64 | 0.54 ms (0.43 ms-0.67 ms) | 1.8x | 0.52 ms | 0.00 ms | 2.4 MiB | 63 |
| Python, SHA-256 (hashlib) | 13.86 ms (12.01 ms-15.52 ms) | 46.0x | 9.22 ms | 4.33 ms | 18.6 MiB | 1356 |
| Python, xxh64 in Python | 12.74 ms (12.25 ms-13.93 ms) | 42.3x | 12.21 ms | 0.00 ms | 18.7 MiB | 1357 |

### small: 40,000 files of 0-8 KiB (cost per file) (2761 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 264.74 ms (263.06 ms-267.58 ms) | 1.0x | 92.18 ms | 173.74 ms | 11.2 MiB | 2513 |
| Assembly, SHA-256 | 310.62 ms (308.70 ms-321.47 ms) | 1.2x | 145.83 ms | 164.21 ms | 11.1 MiB | 2513 |
| C++ -O2, xxh64 | 276.30 ms (275.34 ms-281.93 ms) | 1.0x | 106.79 ms | 169.25 ms | 15.7 MiB | 2443 |
| C++ -O2, SHA-256 (OpenSSL) | 341.09 ms (340.02 ms-349.73 ms) | 1.3x | 160.75 ms | 182.12 ms | 15.8 MiB | 2658 |
| C++ -O2 static, xxh64 | 271.50 ms (269.33 ms-274.81 ms) | 1.0x | 100.66 ms | 170.49 ms | 10.6 MiB | 2380 |
| Python, SHA-256 (hashlib) | 545.08 ms (542.11 ms-547.54 ms) | 2.1x | 351.64 ms | 192.49 ms | 35.3 MiB | 5918 |
| Python, xxh64 in Python | 4.71 s (4.70 s-4.72 s) | 17.8x | 4.42 s | 288.03 ms | 35.2 MiB | 5909 |

### mixed: 8,000 files, 693 MiB, realistic sizes (2441 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 113.50 ms (111.70 ms-115.79 ms) | 1.0x | 41.03 ms | 72.80 ms | 3.7 MiB | 695 |
| Assembly, SHA-256 | 219.02 ms (217.91 ms-221.78 ms) | 1.9x | 144.12 ms | 74.91 ms | 3.7 MiB | 695 |
| C++ -O2, xxh64 | 114.81 ms (114.62 ms-117.09 ms) | 1.0x | 36.26 ms | 78.52 ms | 9.3 MiB | 903 |
| C++ -O2, SHA-256 (OpenSSL) | 224.93 ms (223.88 ms-226.98 ms) | 2.0x | 148.41 ms | 76.20 ms | 11.1 MiB | 980 |
| C++ -O2 static, xxh64 | 113.68 ms (112.67 ms-115.58 ms) | 1.0x | 40.09 ms | 73.50 ms | 4.2 MiB | 668 |
| Python, SHA-256 (hashlib) | 278.77 ms (277.06 ms-282.04 ms) | 2.5x | 191.91 ms | 88.48 ms | 22.4 MiB | 2328 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |

### large: 24 files of 64 MiB, all hashed in full (throughput) (16 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 322.89 ms (322.43 ms-324.57 ms) | 1.0x | 120.12 ms | 203.24 ms | 2.2 MiB | 60 |
| Assembly, SHA-256 | 937.52 ms (936.58 ms-938.68 ms) | 2.9x | 680.90 ms | 256.15 ms | 2.2 MiB | 60 |
| C++ -O2, xxh64 | 313.29 ms (313.00 ms-314.21 ms) | 1.0x | 92.26 ms | 220.62 ms | 8.1 MiB | 351 |
| C++ -O2, SHA-256 (OpenSSL) | 930.28 ms (929.49 ms-931.64 ms) | 2.9x | 728.25 ms | 201.16 ms | 9.7 MiB | 428 |
| C++ -O2 static, xxh64 | 314.09 ms (312.41 ms-317.47 ms) | 1.0x | 104.26 ms | 208.53 ms | 2.6 MiB | 114 |
| Python, SHA-256 (hashlib) | 961.61 ms (959.52 ms-964.69 ms) | 3.0x | 699.59 ms | 259.85 ms | 18.9 MiB | 1422 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |

## Starting up: print one line and exit

| Program | Wall time | User CPU | System CPU | Peak memory |
|---|---|---|---|---|
| Assembly | 0.16 ms | 0.14 ms | 0.00 ms | under 0.3 MiB |
| C++ -O2 (iostream) | 0.85 ms | 0.83 ms | 0.00 ms | 3.8 MiB |
| C++ -O2 static | 0.39 ms | 0.37 ms | 0.00 ms | 1.6 MiB |
| Python | 10.39 ms | 7.15 ms | 3.41 ms | 12.3 MiB |

Measured by bench/asm/measure: from just before the process is created to just after it has exited.

## Hashing 1 GiB in memory

| Program | xxh64 | SHA-256 |
|---|---|---|
| Assembly | 16.37 GB/s | 2.29 GB/s |
| C++ -O2 | 12.54 GB/s | 2.29 GB/s |
| C++ -O3 -march=native | 12.53 GB/s | 2.29 GB/s |
| Python | 0.03 GB/s (plain Python, measured on 16 MiB) | 2.30 GB/s (hashlib: C code) |

All three computed the same hashes: yes.

## Size on disk

| Program | The program file | Stripped (no symbols or debug info) | Everything it needs to run |
|---|---|---|---|
| Assembly | 54.1 KiB | 32.5 KiB | 0.05 MiB (static: nothing else needed) |
| C++ -O2 | 56.5 KiB | 50.5 KiB | 13.57 MiB (with its shared libraries (ldd)) |
| C++ -O2 static | 9264.4 KiB | 7964.4 KiB | 9.05 MiB (static: nothing else needed) |
| Python | 6.8 KiB | 6.8 KiB | 22.21 MiB (the script; total: python3, its libraries and every module it loaded) |
| Assembly: the whole app (also -D/-L/-i, crash reports) | 96.7 KiB | 60.6 KiB | 0.09 MiB (for comparison; not the program measured) |

The whole benchmark took 116 s.
