# nasmkit benchmark: assembly vs C++ vs Python

AMD Ryzen 5 5600X 6-Core Processor, Linux 7.3.6+deb14-amd64; NASM version 3.01; g++ (Debian 16.2.0-8) 16.2.0; Python 3.14.11; OpenSSL 3.6.5 29 Sep 2026 (Library: OpenSSL 3.6.5 29 Sep 2026).
Data in /dev/shm (RAM), so the disk is not measured. Median of the measured runs after one warm-up run; the range is the fastest and slowest run. Every program's output was checked to be identical to the assembly version's before timing. Each process is started and measured by bench/asm/measure, a tiny launcher in assembly, with the kernel's own accounting (wait4): CPU times, peak memory (max RSS; the kernel counts it in steps of 64 pages, so very small programs show as under 0.3 MiB), minor page faults. CPU instruction counts were not available (perf_event_paranoid = 3 on this machine).

## The duplicate finder

### empty: an empty folder: starting up and exiting

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 0.31 ms (0.27 ms-0.42 ms) | 1.0x | 0.29 ms | 0.00 ms | 2.0 MiB | 11 |
| Assembly, SHA-256 | 0.30 ms (0.26 ms-0.52 ms) | 1.0x | 0.28 ms | 0.00 ms | 2.0 MiB | 11 |
| C++ -O2, xxh64 | 1.43 ms (1.13 ms-1.62 ms) | 4.6x | 1.40 ms | 0.00 ms | 7.9 MiB | 300 |
| C++ -O2, SHA-256 (OpenSSL) | 1.44 ms (1.15 ms-1.59 ms) | 4.7x | 1.41 ms | 0.00 ms | 7.9 MiB | 300 |
| C++ -O2 static, xxh64 | 0.55 ms (0.44 ms-0.71 ms) | 1.8x | 0.53 ms | 0.00 ms | 2.4 MiB | 64 |
| Python, SHA-256 (hashlib) | 13.84 ms (12.11 ms-16.69 ms) | 44.8x | 9.25 ms | 4.52 ms | 18.7 MiB | 1385 |
| Python, xxh64 in Python | 13.84 ms (13.10 ms-14.13 ms) | 44.8x | 4.59 ms | 9.18 ms | 18.6 MiB | 1386 |
| Assembly, xxh64, all cores | 0.29 ms (0.27 ms-0.37 ms) | 0.9x | 0.27 ms | 0.00 ms | 2.0 MiB | 11 |
| C++ -O2, xxh64, all cores | 1.49 ms (1.32 ms-1.66 ms) | 4.8x | 1.43 ms | 0.00 ms | 7.9 MiB | 301 |
| Python, SHA-256, threads | 13.36 ms (12.05 ms-16.86 ms) | 43.2x | 9.77 ms | 4.04 ms | 18.9 MiB | 1386 |
| Python, SHA-256, processes | 13.52 ms (12.13 ms-15.92 ms) | 43.8x | 9.17 ms | 4.12 ms | 18.9 MiB | 1387 |
| Python, xxh64 in Python, threads | 13.20 ms (12.43 ms-14.51 ms) | 42.7x | 9.30 ms | 3.10 ms | 19.0 MiB | 1387 |

### small: 40,000 files of 0-8 KiB (cost per file) (2761 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 266.58 ms (264.74 ms-270.73 ms) | 1.0x | 94.08 ms | 172.12 ms | 12.9 MiB | 2750 |
| Assembly, SHA-256 | 311.13 ms (309.25 ms-320.07 ms) | 1.2x | 136.72 ms | 176.64 ms | 12.9 MiB | 2749 |
| C++ -O2, xxh64 | 295.20 ms (293.82 ms-298.26 ms) | 1.1x | 114.19 ms | 182.45 ms | 15.9 MiB | 2667 |
| C++ -O2, SHA-256 (OpenSSL) | 359.68 ms (357.86 ms-365.55 ms) | 1.3x | 186.40 ms | 173.78 ms | 15.9 MiB | 2652 |
| C++ -O2 static, xxh64 | 321.67 ms (319.47 ms-323.16 ms) | 1.2x | 119.13 ms | 202.67 ms | 10.8 MiB | 2452 |
| Python, SHA-256 (hashlib) | 536.75 ms (529.64 ms-546.56 ms) | 2.0x | 337.22 ms | 198.99 ms | 36.0 MiB | 6113 |
| Python, xxh64 in Python | 4.69 s (4.69 s-4.85 s) | 17.6x | 4.51 s | 244.07 ms | 36.2 MiB | 6096 |
| Assembly, xxh64, all cores | 119.35 ms (117.71 ms-124.42 ms) | 0.4x | 121.44 ms | 245.61 ms | 12.9 MiB | 3191 |
| C++ -O2, xxh64, all cores | 124.20 ms (122.32 ms-126.12 ms) | 0.5x | 176.17 ms | 258.56 ms | 16.4 MiB | 3093 |
| Python, SHA-256, threads | 1.63 s (1.51 s-1.74 s) | 6.1x | 1.51 s | 1.45 s | 119.0 MiB | 27823 |
| Python, SHA-256, processes | 447.63 ms (441.58 ms-452.33 ms) | 1.7x | 229.19 ms | 81.06 ms | 45.9 MiB | 8675 |
| Python, xxh64 in Python, threads | 6.83 s (6.72 s-6.94 s) | 25.6x | 6.81 s | 1.05 s | 119.2 MiB | 27638 |

### mixed: 8,000 files, 693 MiB, realistic sizes (2441 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 110.88 ms (109.49 ms-114.32 ms) | 1.0x | 39.96 ms | 70.76 ms | 3.8 MiB | 762 |
| Assembly, SHA-256 | 216.84 ms (215.97 ms-220.58 ms) | 2.0x | 148.01 ms | 69.58 ms | 3.8 MiB | 761 |
| C++ -O2, xxh64 | 117.25 ms (115.76 ms-119.09 ms) | 1.1x | 45.88 ms | 70.28 ms | 9.1 MiB | 862 |
| C++ -O2, SHA-256 (OpenSSL) | 226.15 ms (225.28 ms-228.23 ms) | 2.0x | 154.77 ms | 71.22 ms | 10.8 MiB | 934 |
| C++ -O2 static, xxh64 | 114.66 ms (113.72 ms-117.70 ms) | 1.0x | 46.73 ms | 68.83 ms | 4.0 MiB | 628 |
| Python, SHA-256 (hashlib) | 274.80 ms (273.35 ms-276.41 ms) | 2.5x | 195.18 ms | 80.42 ms | 22.9 MiB | 2455 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |
| Assembly, xxh64, all cores | 52.41 ms (47.93 ms-56.44 ms) | 0.5x | 58.87 ms | 170.24 ms | 5.0 MiB | 1498 |
| C++ -O2, xxh64, all cores | 63.82 ms (51.58 ms-69.14 ms) | 0.6x | 70.68 ms | 175.81 ms | 10.3 MiB | 1281 |
| Python, SHA-256, threads | 360.70 ms (355.96 ms-364.76 ms) | 3.3x | 463.40 ms | 358.28 ms | 35.2 MiB | 5904 |
| Python, SHA-256, processes | 316.51 ms (307.15 ms-321.78 ms) | 2.9x | 110.15 ms | 38.48 ms | 30.3 MiB | 4418 |
| Python, xxh64 in Python, threads | not run (minutes per run; see the hash speed) | | | | | |

### large: 24 files of 64 MiB, all hashed in full (throughput) (16 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 294.06 ms (292.18 ms-306.52 ms) | 1.0x | 112.05 ms | 180.08 ms | 2.0 MiB | 44 |
| Assembly, SHA-256 | 918.17 ms (910.65 ms-931.27 ms) | 3.1x | 730.86 ms | 187.70 ms | 2.0 MiB | 44 |
| C++ -O2, xxh64 | 662.58 ms (455.52 ms-881.18 ms) | 2.3x | 153.42 ms | 270.74 ms | 8.2 MiB | 335 |
| C++ -O2, SHA-256 (OpenSSL) | 1.10 s (902.33 ms-1.13 s) | 3.7x | 811.59 ms | 263.41 ms | 9.6 MiB | 427 |
| C++ -O2 static, xxh64 | 282.16 ms (280.29 ms-284.01 ms) | 1.0x | 112.28 ms | 169.71 ms | 2.5 MiB | 100 |
| Python, SHA-256 (hashlib) | 929.04 ms (926.79 ms-931.12 ms) | 3.2x | 730.94 ms | 200.07 ms | 19.1 MiB | 1449 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |
| Assembly, xxh64, all cores | 81.05 ms (80.37 ms-81.34 ms) | 0.3x | 166.81 ms | 586.95 ms | 2.6 MiB | 554 |
| C++ -O2, xxh64, all cores | 82.90 ms (82.29 ms-83.08 ms) | 0.3x | 181.83 ms | 561.67 ms | 8.9 MiB | 682 |
| Python, SHA-256, threads | 214.66 ms (214.26 ms-217.03 ms) | 0.7x | 1.02 s | 463.07 ms | 25.2 MiB | 3277 |
| Python, SHA-256, processes | 313.24 ms (308.24 ms-334.73 ms) | 1.1x | 67.95 ms | 11.21 ms | 26.6 MiB | 3401 |
| Python, xxh64 in Python, threads | not run (minutes per run; see the hash speed) | | | | | |

## Using all cores

One thread or process per CPU (12 here: 6 cores with 2 threads each), against the same program on one thread. The answers are the same; only the time changes.

| Program | Data | 1 thread | All cores | Faster |
|---|---|---|---|---|
| Assembly (xxh64) | small | 266.58 ms | 119.35 ms | 2.2x |
| Assembly (xxh64) | mixed | 110.88 ms | 52.41 ms | 2.1x |
| Assembly (xxh64) | large | 294.06 ms | 81.05 ms | 3.6x |
| C++ -O2 (xxh64) | small | 295.20 ms | 124.20 ms | 2.4x |
| C++ -O2 (xxh64) | mixed | 117.25 ms | 63.82 ms | 1.8x |
| C++ -O2 (xxh64) | large | 662.58 ms | 82.90 ms | 8.0x |
| Python, hashlib threads | small | 536.75 ms | 1.63 s | 0.3x |
| Python, hashlib threads | mixed | 274.80 ms | 360.70 ms | 0.8x |
| Python, hashlib threads | large | 929.04 ms | 214.66 ms | 4.3x |
| Python, hashlib processes | small | 536.75 ms | 447.63 ms | 1.2x |
| Python, hashlib processes | mixed | 274.80 ms | 316.51 ms | 0.9x |
| Python, hashlib processes | large | 929.04 ms | 313.24 ms | 3.0x |
| Python, xxh64 in Python, threads | small | 4.69 s | 6.83 s | 0.7x |

## Starting up: print one line and exit

| Program | Wall time | User CPU | System CPU | Peak memory |
|---|---|---|---|---|
| Assembly | 0.15 ms | 0.13 ms | 0.00 ms | under 0.3 MiB |
| C++ -O2 (iostream) | 0.87 ms | 0.84 ms | 0.00 ms | 3.9 MiB |
| C++ -O2 static | 0.37 ms | 0.34 ms | 0.00 ms | 1.6 MiB |
| Python | 9.66 ms | 6.41 ms | 3.19 ms | 12.3 MiB |

Measured by bench/asm/measure: from just before the process is created to just after it has exited.

## Hashing 1 GiB in memory

| Program | xxh64 | SHA-256 |
|---|---|---|
| Assembly | 17.07 GB/s | 2.29 GB/s |
| C++ -O2 | 12.65 GB/s | 2.29 GB/s |
| C++ -O3 -march=native | 12.62 GB/s | 2.29 GB/s |
| Python | 0.03 GB/s (plain Python, measured on 16 MiB) | 2.29 GB/s (hashlib: C code) |

All three computed the same hashes: yes.

## Size on disk

| Program | The program file | Stripped (no symbols or debug info) | Everything it needs to run |
|---|---|---|---|
| Assembly | 55.6 KiB | 32.5 KiB | 0.05 MiB (static: nothing else needed) |
| C++ -O2 | 72.5 KiB | 62.6 KiB | 13.59 MiB (with its shared libraries (ldd)) |
| C++ -O2 static | 9276.8 KiB | 7972.4 KiB | 9.06 MiB (static: nothing else needed) |
| Python | 8.7 KiB | 8.7 KiB | 22.21 MiB (the script; total: python3, its libraries and every module it loaded) |
| Assembly: the whole app (also -D/-L/-i, crash reports) | 102.1 KiB | 64.6 KiB | 0.10 MiB (for comparison; not the program measured) |

The whole benchmark took 204 s.
