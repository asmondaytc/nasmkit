# nasmkit benchmark: assembly vs C++ vs Python

AMD Ryzen 5 5600X 6-Core Processor, Linux 7.3.6+deb14-amd64; NASM version 3.01; g++ (Debian 16.2.0-8) 16.2.0; Python 3.14.11; OpenSSL 3.6.5 29 Sep 2026 (Library: OpenSSL 3.6.5 29 Sep 2026).
Data in /dev/shm (RAM), so the disk is not measured. Median of the measured runs after one warm-up run; the range is the fastest and slowest run. Every program's output was checked to be identical to the assembly version's before timing. Each process is started and measured by bench/asm/measure, a tiny launcher in assembly, with the kernel's own accounting (wait4): CPU times, peak memory (max RSS; the kernel counts it in steps of 64 pages, so very small programs show as under 0.3 MiB), minor page faults. CPU instruction counts were not available (perf_event_paranoid = 3 on this machine).

## The duplicate finder

### empty: an empty folder: starting up and exiting

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 0.29 ms (0.28 ms-0.40 ms) | 1.0x | 0.27 ms | 0.00 ms | 2.0 MiB | 11 |
| Assembly, SHA-256 | 0.29 ms (0.26 ms-0.52 ms) | 1.0x | 0.26 ms | 0.00 ms | 2.0 MiB | 11 |
| C++ -O2, xxh64 | 1.48 ms (1.24 ms-1.74 ms) | 5.1x | 1.42 ms | 0.00 ms | 7.9 MiB | 299 |
| C++ -O2, SHA-256 (OpenSSL) | 1.47 ms (1.30 ms-1.68 ms) | 5.1x | 1.41 ms | 0.00 ms | 7.9 MiB | 300 |
| C++ -O2 static, xxh64 | 0.51 ms (0.44 ms-0.67 ms) | 1.8x | 0.49 ms | 0.00 ms | 2.4 MiB | 64 |
| Python, SHA-256 (hashlib) | 13.22 ms (11.98 ms-15.00 ms) | 45.6x | 8.84 ms | 4.32 ms | 18.7 MiB | 1385 |
| Python, xxh64 in Python | 13.08 ms (12.86 ms-14.11 ms) | 45.1x | 8.55 ms | 4.35 ms | 18.8 MiB | 1386 |
| Assembly, xxh64, all cores | 0.29 ms (0.26 ms-0.43 ms) | 1.0x | 0.26 ms | 0.00 ms | 2.0 MiB | 11 |
| C++ -O2, xxh64, all cores | 1.50 ms (1.25 ms-1.79 ms) | 5.2x | 1.45 ms | 0.00 ms | 7.9 MiB | 301 |
| Python, SHA-256, threads | 13.33 ms (12.01 ms-15.74 ms) | 45.9x | 9.65 ms | 4.00 ms | 18.9 MiB | 1386 |
| Python, SHA-256, processes | 13.34 ms (11.98 ms-14.98 ms) | 46.0x | 9.29 ms | 4.15 ms | 18.9 MiB | 1388 |
| Python, xxh64 in Python, threads | 13.44 ms (13.31 ms-13.48 ms) | 46.3x | 13.27 ms | 0.00 ms | 19.0 MiB | 1388 |

### small: 40,000 files of 0-8 KiB (cost per file) (2761 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 264.25 ms (261.72 ms-269.50 ms) | 1.0x | 94.82 ms | 170.24 ms | 12.9 MiB | 2749 |
| Assembly, SHA-256 | 308.95 ms (304.70 ms-316.94 ms) | 1.2x | 142.48 ms | 167.97 ms | 12.9 MiB | 2749 |
| C++ -O2, xxh64 | 294.45 ms (293.11 ms-304.81 ms) | 1.1x | 121.83 ms | 172.10 ms | 16.4 MiB | 2668 |
| C++ -O2, SHA-256 (OpenSSL) | 360.97 ms (355.63 ms-368.06 ms) | 1.4x | 179.63 ms | 181.66 ms | 16.5 MiB | 2694 |
| C++ -O2 static, xxh64 | 321.01 ms (318.00 ms-333.10 ms) | 1.2x | 105.84 ms | 214.35 ms | 11.1 MiB | 2292 |
| Python, SHA-256 (hashlib) | 530.49 ms (526.83 ms-535.00 ms) | 2.0x | 338.07 ms | 194.45 ms | 36.2 MiB | 6113 |
| Python, xxh64 in Python | 4.67 s (4.66 s-4.70 s) | 17.7x | 4.42 s | 248.01 ms | 35.9 MiB | 6095 |
| Assembly, xxh64, all cores | 115.90 ms (113.52 ms-118.14 ms) | 0.4x | 113.34 ms | 250.24 ms | 12.9 MiB | 3200 |
| C++ -O2, xxh64, all cores | 119.77 ms (118.10 ms-121.40 ms) | 0.5x | 168.29 ms | 260.26 ms | 16.7 MiB | 3093 |
| Python, SHA-256, threads | 1.50 s (1.49 s-1.51 s) | 5.7x | 1.43 s | 1.33 s | 119.0 MiB | 27907 |
| Python, SHA-256, processes | 443.12 ms (439.73 ms-454.06 ms) | 1.7x | 231.78 ms | 78.50 ms | 46.0 MiB | 8669 |
| Python, xxh64 in Python, threads | 6.65 s (6.64 s-6.65 s) | 25.2x | 6.67 s | 995.46 ms | 119.3 MiB | 27685 |

### mixed: 8,000 files, 693 MiB, realistic sizes (2441 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 108.35 ms (107.21 ms-110.54 ms) | 1.0x | 40.41 ms | 67.69 ms | 3.8 MiB | 762 |
| Assembly, SHA-256 | 215.64 ms (214.50 ms-218.34 ms) | 2.0x | 144.42 ms | 71.41 ms | 3.7 MiB | 762 |
| C++ -O2, xxh64 | 115.52 ms (113.29 ms-120.70 ms) | 1.1x | 41.01 ms | 73.81 ms | 9.1 MiB | 861 |
| C++ -O2, SHA-256 (OpenSSL) | 224.63 ms (223.68 ms-226.98 ms) | 2.1x | 152.84 ms | 71.55 ms | 10.8 MiB | 934 |
| C++ -O2 static, xxh64 | 113.11 ms (111.89 ms-114.98 ms) | 1.0x | 42.74 ms | 71.11 ms | 4.0 MiB | 627 |
| Python, SHA-256 (hashlib) | 271.94 ms (270.38 ms-274.62 ms) | 2.5x | 195.44 ms | 77.27 ms | 23.0 MiB | 2455 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |
| Assembly, xxh64, all cores | 53.88 ms (47.82 ms-56.78 ms) | 0.5x | 65.97 ms | 160.48 ms | 5.0 MiB | 1498 |
| C++ -O2, xxh64, all cores | 64.23 ms (58.36 ms-70.24 ms) | 0.6x | 68.07 ms | 177.58 ms | 10.4 MiB | 1284 |
| Python, SHA-256, threads | 345.14 ms (340.26 ms-348.51 ms) | 3.2x | 451.28 ms | 347.27 ms | 35.1 MiB | 5893 |
| Python, SHA-256, processes | 312.71 ms (308.53 ms-318.49 ms) | 2.9x | 105.12 ms | 44.36 ms | 30.3 MiB | 4418 |
| Python, xxh64 in Python, threads | not run (minutes per run; see the hash speed) | | | | | |

### large: 24 files of 64 MiB, all hashed in full (throughput) (16 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 285.29 ms (284.04 ms-287.64 ms) | 1.0x | 116.50 ms | 168.72 ms | 2.1 MiB | 44 |
| Assembly, SHA-256 | 896.34 ms (896.04 ms-898.64 ms) | 3.1x | 715.97 ms | 179.99 ms | 2.1 MiB | 44 |
| C++ -O2, xxh64 | 274.44 ms (274.36 ms-276.17 ms) | 1.0x | 115.30 ms | 159.03 ms | 8.2 MiB | 336 |
| C++ -O2, SHA-256 (OpenSSL) | 889.38 ms (887.57 ms-891.36 ms) | 3.1x | 725.56 ms | 164.52 ms | 9.7 MiB | 428 |
| C++ -O2 static, xxh64 | 274.45 ms (273.47 ms-278.02 ms) | 1.0x | 108.95 ms | 165.42 ms | 2.5 MiB | 100 |
| Python, SHA-256 (hashlib) | 918.01 ms (917.63 ms-919.44 ms) | 3.2x | 723.49 ms | 195.86 ms | 18.9 MiB | 1449 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |
| Assembly, xxh64, all cores | 77.83 ms (76.47 ms-93.37 ms) | 0.3x | 185.09 ms | 555.27 ms | 2.6 MiB | 553 |
| C++ -O2, xxh64, all cores | 81.16 ms (77.74 ms-82.92 ms) | 0.3x | 167.31 ms | 538.40 ms | 8.9 MiB | 682 |
| Python, SHA-256, threads | 212.03 ms (207.83 ms-212.70 ms) | 0.7x | 1.02 s | 451.31 ms | 25.3 MiB | 3277 |
| Python, SHA-256, processes | 311.92 ms (309.16 ms-314.55 ms) | 1.1x | 61.97 ms | 17.70 ms | 26.5 MiB | 3399 |
| Python, xxh64 in Python, threads | not run (minutes per run; see the hash speed) | | | | | |

## Using all cores

One thread or process per CPU (12 here: 6 cores with 2 threads each), against the same program on one thread. The answers are the same; only the time changes.

| Program | Data | 1 thread | All cores | Faster |
|---|---|---|---|---|
| Assembly (xxh64) | small | 264.25 ms | 115.90 ms | 2.3x |
| Assembly (xxh64) | mixed | 108.35 ms | 53.88 ms | 2.0x |
| Assembly (xxh64) | large | 285.29 ms | 77.83 ms | 3.7x |
| C++ -O2 (xxh64) | small | 294.45 ms | 119.77 ms | 2.5x |
| C++ -O2 (xxh64) | mixed | 115.52 ms | 64.23 ms | 1.8x |
| C++ -O2 (xxh64) | large | 274.44 ms | 81.16 ms | 3.4x |
| Python, hashlib threads | small | 530.49 ms | 1.50 s | 0.4x |
| Python, hashlib threads | mixed | 271.94 ms | 345.14 ms | 0.8x |
| Python, hashlib threads | large | 918.01 ms | 212.03 ms | 4.3x |
| Python, hashlib processes | small | 530.49 ms | 443.12 ms | 1.2x |
| Python, hashlib processes | mixed | 271.94 ms | 312.71 ms | 0.9x |
| Python, hashlib processes | large | 918.01 ms | 311.92 ms | 2.9x |
| Python, xxh64 in Python, threads | small | 4.67 s | 6.65 s | 0.7x |

## Starting up: print one line and exit

| Program | Wall time | User CPU | System CPU | Peak memory |
|---|---|---|---|---|
| Assembly | 0.15 ms | 0.13 ms | 0.00 ms | under 0.3 MiB |
| C++ -O2 (iostream) | 0.89 ms | 0.87 ms | 0.00 ms | 3.9 MiB |
| C++ -O2 static | 0.36 ms | 0.34 ms | 0.00 ms | 1.6 MiB |
| Python | 9.69 ms | 6.40 ms | 3.23 ms | 12.3 MiB |

Measured by bench/asm/measure: from just before the process is created to just after it has exited.

## Hashing 1 GiB in memory

| Program | xxh64 | SHA-256 |
|---|---|---|
| Assembly | 17.14 GB/s | 2.29 GB/s |
| C++ -O2 | 12.64 GB/s | 2.29 GB/s |
| C++ -O3 -march=native | 12.62 GB/s | 2.29 GB/s |
| Python | 0.03 GB/s (plain Python, measured on 16 MiB) | 2.30 GB/s (hashlib: C code) |

All three computed the same hashes: yes.

## Size on disk

| Program | The program file | Stripped (no symbols or debug info) | Everything it needs to run |
|---|---|---|---|
| Assembly | 55.8 KiB | 32.5 KiB | 0.05 MiB (static: nothing else needed) |
| C++ -O2 | 72.5 KiB | 62.6 KiB | 13.59 MiB (with its shared libraries (ldd)) |
| C++ -O2 static | 9276.8 KiB | 7972.4 KiB | 9.06 MiB (static: nothing else needed) |
| Python | 8.7 KiB | 8.7 KiB | 22.21 MiB (the script; total: python3, its libraries and every module it loaded) |
| Assembly: the whole app (also -D/-L/-i, crash reports) | 102.4 KiB | 64.6 KiB | 0.10 MiB (for comparison; not the program measured) |

The whole benchmark took 193 s.
