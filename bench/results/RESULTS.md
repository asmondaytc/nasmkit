# nasmkit benchmark: assembly vs C++ vs Python

AMD Ryzen 5 5600X 6-Core Processor, Linux 7.3.6+deb14-amd64; NASM version 3.01; g++ (Debian 16.2.0-8) 16.2.0; Python 3.14.11; OpenSSL 3.6.5 29 Sep 2026 (Library: OpenSSL 3.6.5 29 Sep 2026).
Data in /dev/shm (RAM), so the disk is not measured. Median of the measured runs after one warm-up run; the range is the fastest and slowest run. Every program's output was checked to be identical to the assembly version's before timing. Each process is started and measured by bench/asm/measure, a tiny launcher in assembly, with the kernel's own accounting (wait4): CPU times, peak memory (max RSS; the kernel counts it in steps of 64 pages, so very small programs show as under 0.3 MiB), minor page faults. CPU instruction counts were not available (perf_event_paranoid = 3 on this machine).

## The duplicate finder

### empty: an empty folder: starting up and exiting

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 0.28 ms (0.26 ms-0.48 ms) | 1.0x | 0.26 ms | 0.00 ms | 2.0 MiB | 11 |
| Assembly, SHA-256 | 0.29 ms (0.26 ms-0.44 ms) | 1.0x | 0.26 ms | 0.00 ms | 2.0 MiB | 11 |
| C++ -O2, xxh64 | 1.50 ms (1.30 ms-1.85 ms) | 5.3x | 1.43 ms | 0.00 ms | 7.9 MiB | 300 |
| C++ -O2, SHA-256 (OpenSSL) | 1.48 ms (1.29 ms-1.68 ms) | 5.2x | 1.42 ms | 0.00 ms | 7.9 MiB | 300 |
| C++ -O2 static, xxh64 | 0.55 ms (0.44 ms-0.66 ms) | 1.9x | 0.50 ms | 0.00 ms | 2.4 MiB | 64 |
| Python, SHA-256 (hashlib) | 13.25 ms (12.00 ms-15.03 ms) | 46.7x | 9.01 ms | 4.09 ms | 18.7 MiB | 1385 |
| Python, xxh64 in Python | 13.18 ms (13.13 ms-13.87 ms) | 46.4x | 13.14 ms | 0.00 ms | 18.8 MiB | 1386 |
| Assembly, xxh64, all cores | 0.61 ms (0.55 ms-0.92 ms) | 2.2x | 1.06 ms | 0.00 ms | 2.0 MiB | 40 |
| C++ -O2, xxh64, all cores | 1.52 ms (1.32 ms-1.90 ms) | 5.4x | 1.45 ms | 0.00 ms | 7.9 MiB | 301 |
| Python, SHA-256, threads | 13.27 ms (12.06 ms-14.66 ms) | 46.7x | 9.18 ms | 4.05 ms | 18.9 MiB | 1386 |
| Python, SHA-256, processes | 13.18 ms (12.02 ms-14.60 ms) | 46.4x | 9.05 ms | 4.22 ms | 18.9 MiB | 1387 |
| Python, xxh64 in Python, threads | 13.64 ms (13.39 ms-13.99 ms) | 48.0x | 9.69 ms | 4.26 ms | 18.9 MiB | 1385 |

### small: 40,000 files of 0-8 KiB (cost per file) (2761 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 254.84 ms (250.32 ms-282.76 ms) | 1.0x | 92.42 ms | 163.02 ms | 12.9 MiB | 2749 |
| Assembly, SHA-256 | 299.14 ms (297.11 ms-300.37 ms) | 1.2x | 114.59 ms | 184.21 ms | 12.8 MiB | 2749 |
| C++ -O2, xxh64 | 291.25 ms (288.28 ms-294.78 ms) | 1.1x | 121.16 ms | 169.97 ms | 15.4 MiB | 2856 |
| C++ -O2, SHA-256 (OpenSSL) | 355.80 ms (352.57 ms-359.18 ms) | 1.4x | 183.08 ms | 171.98 ms | 15.9 MiB | 2650 |
| C++ -O2 static, xxh64 | 320.96 ms (319.40 ms-322.68 ms) | 1.3x | 125.23 ms | 196.11 ms | 10.7 MiB | 2545 |
| Python, SHA-256 (hashlib) | 530.32 ms (522.15 ms-534.89 ms) | 2.1x | 344.00 ms | 188.74 ms | 36.1 MiB | 6113 |
| Python, xxh64 in Python | 4.67 s (4.66 s-4.81 s) | 18.3x | 4.48 s | 192.16 ms | 36.1 MiB | 6095 |
| Assembly, xxh64, all cores | 68.69 ms (68.03 ms-72.09 ms) | 0.3x | 142.35 ms | 309.77 ms | 12.0 MiB | 4079 |
| C++ -O2, xxh64, all cores | 119.99 ms (117.55 ms-121.11 ms) | 0.5x | 185.88 ms | 244.37 ms | 15.9 MiB | 3049 |
| Python, SHA-256, threads | 1.49 s (1.48 s-1.50 s) | 5.8x | 1.42 s | 1.32 s | 119.0 MiB | 27814 |
| Python, SHA-256, processes | 442.85 ms (440.17 ms-444.84 ms) | 1.7x | 226.46 ms | 82.55 ms | 45.9 MiB | 8672 |
| Python, xxh64 in Python, threads | 6.63 s (6.61 s-6.64 s) | 26.0x | 6.66 s | 1.01 s | 119.1 MiB | 27732 |

### mixed: 8,000 files, 693 MiB, realistic sizes (2441 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 106.31 ms (104.52 ms-107.69 ms) | 1.0x | 42.70 ms | 63.02 ms | 3.8 MiB | 761 |
| Assembly, SHA-256 | 212.78 ms (210.56 ms-214.23 ms) | 2.0x | 143.29 ms | 68.58 ms | 3.8 MiB | 762 |
| C++ -O2, xxh64 | 114.09 ms (112.40 ms-115.58 ms) | 1.1x | 46.34 ms | 67.34 ms | 9.1 MiB | 862 |
| C++ -O2, SHA-256 (OpenSSL) | 223.50 ms (220.51 ms-225.42 ms) | 2.1x | 152.04 ms | 68.76 ms | 10.8 MiB | 935 |
| C++ -O2 static, xxh64 | 111.35 ms (110.45 ms-112.68 ms) | 1.0x | 51.34 ms | 59.88 ms | 4.1 MiB | 628 |
| Python, SHA-256 (hashlib) | 271.63 ms (269.50 ms-274.14 ms) | 2.6x | 187.77 ms | 85.07 ms | 22.9 MiB | 2457 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |
| Assembly, xxh64, all cores | 35.12 ms (31.68 ms-43.14 ms) | 0.3x | 66.35 ms | 188.89 ms | 4.7 MiB | 1698 |
| C++ -O2, xxh64, all cores | 62.77 ms (51.34 ms-66.10 ms) | 0.6x | 71.11 ms | 175.25 ms | 10.5 MiB | 1282 |
| Python, SHA-256, threads | 342.49 ms (335.90 ms-345.82 ms) | 3.2x | 438.84 ms | 366.96 ms | 35.2 MiB | 5895 |
| Python, SHA-256, processes | 311.46 ms (309.30 ms-316.76 ms) | 2.9x | 109.07 ms | 39.27 ms | 30.4 MiB | 4421 |
| Python, xxh64 in Python, threads | not run (minutes per run; see the hash speed) | | | | | |

### large: 24 files of 64 MiB, all hashed in full (throughput) (16 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 314.62 ms (311.08 ms-322.89 ms) | 1.0x | 104.69 ms | 209.85 ms | 2.0 MiB | 45 |
| Assembly, SHA-256 | 935.85 ms (935.16 ms-938.07 ms) | 3.0x | 733.23 ms | 204.72 ms | 2.0 MiB | 45 |
| C++ -O2, xxh64 | 307.23 ms (302.89 ms-311.81 ms) | 1.0x | 109.19 ms | 195.21 ms | 7.9 MiB | 335 |
| C++ -O2, SHA-256 (OpenSSL) | 927.88 ms (927.07 ms-930.71 ms) | 2.9x | 715.51 ms | 212.28 ms | 9.5 MiB | 428 |
| C++ -O2 static, xxh64 | 307.58 ms (305.28 ms-310.35 ms) | 1.0x | 112.12 ms | 194.75 ms | 2.5 MiB | 101 |
| Python, SHA-256 (hashlib) | 954.17 ms (952.33 ms-956.12 ms) | 3.0x | 742.63 ms | 212.58 ms | 19.0 MiB | 1450 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |
| Assembly, xxh64, all cores | 90.98 ms (90.49 ms-91.38 ms) | 0.3x | 162.03 ms | 681.79 ms | 2.5 MiB | 569 |
| C++ -O2, xxh64, all cores | 91.57 ms (91.36 ms-92.27 ms) | 0.3x | 177.61 ms | 655.19 ms | 9.0 MiB | 681 |
| Python, SHA-256, threads | 213.86 ms (213.58 ms-216.13 ms) | 0.7x | 1.02 s | 491.96 ms | 25.1 MiB | 3277 |
| Python, SHA-256, processes | 312.41 ms (308.83 ms-315.13 ms) | 1.0x | 58.64 ms | 20.75 ms | 26.7 MiB | 3400 |
| Python, xxh64 in Python, threads | not run (minutes per run; see the hash speed) | | | | | |

## Using all cores

One thread or process per CPU (12 here: 6 cores with 2 threads each), against the same program on one thread. The answers are the same; only the time changes.

| Program | Data | 1 thread | All cores | Faster |
|---|---|---|---|---|
| Assembly (xxh64) | small | 254.84 ms | 68.69 ms | 3.7x |
| Assembly (xxh64) | mixed | 106.31 ms | 35.12 ms | 3.0x |
| Assembly (xxh64) | large | 314.62 ms | 90.98 ms | 3.5x |
| C++ -O2 (xxh64) | small | 291.25 ms | 119.99 ms | 2.4x |
| C++ -O2 (xxh64) | mixed | 114.09 ms | 62.77 ms | 1.8x |
| C++ -O2 (xxh64) | large | 307.23 ms | 91.57 ms | 3.4x |
| Python, hashlib threads | small | 530.32 ms | 1.49 s | 0.4x |
| Python, hashlib threads | mixed | 271.63 ms | 342.49 ms | 0.8x |
| Python, hashlib threads | large | 954.17 ms | 213.86 ms | 4.5x |
| Python, hashlib processes | small | 530.32 ms | 442.85 ms | 1.2x |
| Python, hashlib processes | mixed | 271.63 ms | 311.46 ms | 0.9x |
| Python, hashlib processes | large | 954.17 ms | 312.41 ms | 3.1x |
| Python, xxh64 in Python, threads | small | 4.67 s | 6.63 s | 0.7x |

## Starting up: print one line and exit

| Program | Wall time | User CPU | System CPU | Peak memory |
|---|---|---|---|---|
| Assembly | 0.15 ms | 0.13 ms | 0.00 ms | under 0.3 MiB |
| C++ -O2 (iostream) | 0.90 ms | 0.87 ms | 0.00 ms | 3.8 MiB |
| C++ -O2 static | 0.37 ms | 0.34 ms | 0.00 ms | 1.6 MiB |
| Python | 9.70 ms | 6.33 ms | 3.25 ms | 12.3 MiB |

Measured by bench/asm/measure: from just before the process is created to just after it has exited.

## Hashing 1 GiB in memory

| Program | xxh64 | SHA-256 |
|---|---|---|
| Assembly | 17.18 GB/s | 2.29 GB/s |
| C++ -O2 | 12.62 GB/s | 2.29 GB/s |
| C++ -O3 -march=native | 12.62 GB/s | 2.29 GB/s |
| Python | 0.03 GB/s (plain Python, measured on 16 MiB) | 2.29 GB/s (hashlib: C code) |

All three computed the same hashes: yes.

## Size on disk

| Program | The program file | Stripped (no symbols or debug info) | Everything it needs to run |
|---|---|---|---|
| Assembly | 61.9 KiB | 36.5 KiB | 0.06 MiB (static: nothing else needed) |
| C++ -O2 | 72.5 KiB | 62.6 KiB | 13.59 MiB (with its shared libraries (ldd)) |
| C++ -O2 static | 9276.8 KiB | 7972.4 KiB | 9.06 MiB (static: nothing else needed) |
| Python | 8.7 KiB | 8.7 KiB | 22.21 MiB (the script; total: python3, its libraries and every module it loaded) |
| Assembly: the whole app (also -D/-L/-i, crash reports) | 104.6 KiB | 64.6 KiB | 0.10 MiB (for comparison; not the program measured) |

The whole benchmark took 191 s.
