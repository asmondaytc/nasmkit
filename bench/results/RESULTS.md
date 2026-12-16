# nasmkit benchmark: assembly vs C++ vs Python

AMD Ryzen 5 5600X 6-Core Processor, Linux 7.3.6+deb14-amd64; NASM version 3.01; g++ (Debian 16.2.0-8) 16.2.0; Python 3.14.11; OpenSSL 3.6.5 29 Sep 2026 (Library: OpenSSL 3.6.5 29 Sep 2026).
Data in /dev/shm (RAM), so the disk is not measured. Median of the measured runs after one warm-up run; the range is the fastest and slowest run. Every program's output was checked to be identical to the assembly version's before timing. Each process is started and measured by bench/asm/measure, a tiny launcher in assembly, with the kernel's own accounting (wait4): CPU times, peak memory (max RSS; the kernel counts it in steps of 64 pages, so very small programs show as under 0.3 MiB), minor page faults. CPU instruction counts were not available (perf_event_paranoid = 3 on this machine).

## The duplicate finder

### empty: an empty folder: starting up and exiting

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 0.30 ms (0.26 ms-0.46 ms) | 1.0x | 0.28 ms | 0.00 ms | 2.0 MiB | 11 |
| Assembly, SHA-256 | 0.30 ms (0.26 ms-0.48 ms) | 1.0x | 0.28 ms | 0.00 ms | 2.0 MiB | 11 |
| C++ -O2, xxh64 | 1.46 ms (1.42 ms-1.70 ms) | 4.8x | 1.43 ms | 0.00 ms | 7.9 MiB | 301 |
| C++ -O2, SHA-256 (OpenSSL) | 1.46 ms (1.18 ms-1.60 ms) | 4.8x | 1.42 ms | 0.00 ms | 7.9 MiB | 301 |
| C++ -O2 static, xxh64 | 0.54 ms (0.43 ms-0.65 ms) | 1.8x | 0.52 ms | 0.00 ms | 2.4 MiB | 63 |
| Python, SHA-256 (hashlib) | 13.87 ms (11.98 ms-15.83 ms) | 45.7x | 9.55 ms | 4.18 ms | 18.6 MiB | 1356 |
| Python, xxh64 in Python | 12.19 ms (12.12 ms-14.37 ms) | 40.1x | 4.78 ms | 8.04 ms | 18.7 MiB | 1356 |

### small: 40,000 files of 0-8 KiB (cost per file) (2761 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 292.52 ms (288.17 ms-296.13 ms) | 1.0x | 116.48 ms | 175.88 ms | 14.3 MiB | 5397 |
| Assembly, SHA-256 | 335.00 ms (332.83 ms-342.07 ms) | 1.1x | 165.30 ms | 172.05 ms | 14.4 MiB | 5397 |
| C++ -O2, xxh64 | 274.86 ms (273.63 ms-276.72 ms) | 0.9x | 111.20 ms | 164.44 ms | 16.2 MiB | 2581 |
| C++ -O2, SHA-256 (OpenSSL) | 342.07 ms (339.77 ms-346.73 ms) | 1.2x | 169.46 ms | 173.78 ms | 16.2 MiB | 2658 |
| C++ -O2 static, xxh64 | 270.76 ms (269.18 ms-275.77 ms) | 0.9x | 108.60 ms | 161.59 ms | 10.9 MiB | 2216 |
| Python, SHA-256 (hashlib) | 542.40 ms (538.96 ms-545.21 ms) | 1.9x | 350.95 ms | 192.35 ms | 35.4 MiB | 5919 |
| Python, xxh64 in Python | 4.71 s (4.70 s-4.72 s) | 16.1x | 4.42 s | 300.18 ms | 35.3 MiB | 5912 |

### mixed: 8,000 files, 693 MiB, realistic sizes (2441 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 121.01 ms (120.31 ms-123.25 ms) | 1.0x | 53.44 ms | 67.34 ms | 4.4 MiB | 1896 |
| Assembly, SHA-256 | 228.30 ms (227.08 ms-231.21 ms) | 1.9x | 144.89 ms | 84.44 ms | 4.4 MiB | 1897 |
| C++ -O2, xxh64 | 119.63 ms (118.43 ms-122.92 ms) | 1.0x | 39.97 ms | 81.25 ms | 9.3 MiB | 903 |
| C++ -O2, SHA-256 (OpenSSL) | 229.79 ms (226.99 ms-236.73 ms) | 1.9x | 143.46 ms | 85.88 ms | 11.0 MiB | 979 |
| C++ -O2 static, xxh64 | 117.66 ms (116.47 ms-119.40 ms) | 1.0x | 41.04 ms | 77.03 ms | 4.2 MiB | 667 |
| Python, SHA-256 (hashlib) | 282.87 ms (278.98 ms-286.23 ms) | 2.3x | 178.94 ms | 102.10 ms | 22.4 MiB | 2328 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |

### large: 24 files of 64 MiB, all hashed in full (throughput) (16 duplicate files found)

| Program | Wall time | vs assembly | User CPU | System CPU | Peak memory | Page faults |
|---|---|---|---|---|---|---|
| Assembly, xxh64 | 328.35 ms (326.98 ms-330.64 ms) | 1.0x | 104.12 ms | 224.12 ms | 2.2 MiB | 67 |
| Assembly, SHA-256 | 941.85 ms (940.97 ms-943.56 ms) | 2.9x | 718.32 ms | 223.45 ms | 2.0 MiB | 66 |
| C++ -O2, xxh64 | 317.30 ms (316.65 ms-319.07 ms) | 1.0x | 120.06 ms | 196.60 ms | 8.0 MiB | 352 |
| C++ -O2, SHA-256 (OpenSSL) | 934.42 ms (933.91 ms-935.09 ms) | 2.8x | 697.64 ms | 236.72 ms | 9.7 MiB | 429 |
| C++ -O2 static, xxh64 | 316.41 ms (315.98 ms-318.91 ms) | 1.0x | 116.13 ms | 200.23 ms | 2.6 MiB | 114 |
| Python, SHA-256 (hashlib) | 965.17 ms (961.27 ms-966.45 ms) | 2.9x | 732.19 ms | 232.06 ms | 18.9 MiB | 1420 |
| Python, xxh64 in Python | not run (minutes per run; see the hash speed) | | | | | |

## Starting up: print one line and exit

| Program | Wall time | User CPU | System CPU | Peak memory |
|---|---|---|---|---|
| Assembly | 0.16 ms | 0.14 ms | 0.00 ms | under 0.3 MiB |
| C++ -O2 (iostream) | 0.86 ms | 0.84 ms | 0.00 ms | 3.9 MiB |
| C++ -O2 static | 0.39 ms | 0.37 ms | 0.00 ms | 1.6 MiB |
| Python | 10.63 ms | 7.28 ms | 3.41 ms | 12.3 MiB |

Measured by bench/asm/measure: from just before the process is created to just after it has exited.

## Hashing 1 GiB in memory

| Program | xxh64 | SHA-256 |
|---|---|---|
| Assembly | 16.62 GB/s | 2.29 GB/s |
| C++ -O2 | 12.50 GB/s | 2.29 GB/s |
| C++ -O3 -march=native | 12.46 GB/s | 2.29 GB/s |
| Python | 0.03 GB/s (plain Python, measured on 16 MiB) | 2.29 GB/s (hashlib: C code) |

All three computed the same hashes: yes.

## Size on disk

| Program | The program file | Stripped (no symbols or debug info) | Everything it needs to run |
|---|---|---|---|
| Assembly | 52.9 KiB | 32.5 KiB | 0.05 MiB (static: nothing else needed) |
| C++ -O2 | 56.5 KiB | 50.5 KiB | 13.57 MiB (with its shared libraries (ldd)) |
| C++ -O2 static | 9264.4 KiB | 7964.4 KiB | 9.05 MiB (static: nothing else needed) |
| Python | 6.8 KiB | 6.8 KiB | 22.21 MiB (the script; total: python3, its libraries and every module it loaded) |
| Assembly: the whole app (also -D/-L/-i, crash reports) | 91.4 KiB | 56.6 KiB | 0.09 MiB (for comparison; not the program measured) |

The whole benchmark took 113 s.
