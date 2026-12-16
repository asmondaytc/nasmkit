# seek against grep and ripgrep

AMD Ryzen 5 5600X 6-Core Processor, 12 threads, Linux 7.3.6+deb14-amd64; grep (GNU grep) 3.12; ripgrep 16.0.0.
tree: 53,960 files, 834 MiB (a copy of /usr/include and /usr/lib/python3); big: one 1 GiB text file. All in /dev/shm (memory), so the disk is not measured. Wall time, median of 10 runs after a warm-up; peak memory (max RSS). Every program found the same lines (binary-file notes aside).

### a rare word in many files: `PyErr_SetString` in tree (326 lines)

| program | time | CPU time | memory |
|---|---:|---:|---:|
| seek (assembly), all cores | 45.2 ms | 522 ms | 14.6 MiB |
| seek, 1 thread | 319.5 ms | 320 ms | 11.6 MiB |
| GNU grep -rnF (C locale) | 938.9 ms | 938 ms | 9.2 MiB |
| GNU grep -rnF (UTF-8 locale) | 937.8 ms | 938 ms | 11.6 MiB |
| ripgrep -nF, all cores | 61.5 ms | 669 ms | 30.5 MiB |
| ripgrep -nF, 1 thread | 534.4 ms | 533 ms | 11.0 MiB |

### nothing found: reading and scanning only: `zqxjkvbwhy` in tree (0 lines)

| program | time | CPU time | memory |
|---|---:|---:|---:|
| seek (assembly), all cores | 49.9 ms | 567 ms | 58.3 MiB |
| seek, 1 thread | 340.0 ms | 340 ms | 52.2 MiB |
| GNU grep -rnF (C locale) | 1,231.7 ms | 1,228 ms | 9.1 MiB |
| GNU grep -rnF (UTF-8 locale) | 1,235.3 ms | 1,237 ms | 11.4 MiB |
| ripgrep -nF, all cores | 61.0 ms | 662 ms | 30.7 MiB |
| ripgrep -nF, 1 thread | 533.8 ms | 535 ms | 11.1 MiB |

### a common word: 240,000 lines of output: `define` in tree (242,374 lines)

| program | time | CPU time | memory |
|---|---:|---:|---:|
| seek (assembly), all cores | 89.9 ms | 647 ms | 17.7 MiB |
| seek, 1 thread | 391.0 ms | 391 ms | 11.7 MiB |
| GNU grep -rnF (C locale) | 1,144.5 ms | 1,144 ms | 9.2 MiB |
| GNU grep -rnF (UTF-8 locale) | 1,152.4 ms | 1,153 ms | 11.7 MiB |
| ripgrep -nF, all cores | 89.0 ms | 767 ms | 47.0 MiB |
| ripgrep -nF, 1 thread | 590.4 ms | 597 ms | 11.0 MiB |

### ignoring case: `-i pyerr_setstring` in tree (326 lines)

| program | time | CPU time | memory |
|---|---:|---:|---:|
| seek (assembly), all cores | 45.7 ms | 519 ms | 16.2 MiB |
| seek, 1 thread | 321.1 ms | 320 ms | 11.6 MiB |
| GNU grep -rnF (C locale) | 967.4 ms | 967 ms | 9.3 MiB |
| GNU grep -rnF (UTF-8 locale) | 1,082.5 ms | 1,082 ms | 11.8 MiB |
| ripgrep -nF, all cores | 63.3 ms | 693 ms | 31.3 MiB |
| ripgrep -nF, 1 thread | 550.8 ms | 551 ms | 11.5 MiB |

### whole words: `-w PyErr` in tree (1 lines)

| program | time | CPU time | memory |
|---|---:|---:|---:|
| seek (assembly), all cores | 50.1 ms | 567 ms | 58.8 MiB |
| seek, 1 thread | 342.1 ms | 340 ms | 52.2 MiB |
| GNU grep -rnF (C locale) | 1,405.1 ms | 1,412 ms | 9.3 MiB |
| GNU grep -rnF (UTF-8 locale) | 1,405.3 ms | 1,406 ms | 11.6 MiB |
| ripgrep -nF, all cores | 60.9 ms | 668 ms | 31.5 MiB |
| ripgrep -nF, 1 thread | 534.8 ms | 533 ms | 11.1 MiB |

### one 1 GiB file, nothing found: search speed: `zqxjkvbwhy` in big (0 lines)

| program | time | CPU time | memory |
|---|---:|---:|---:|
| seek (assembly), all cores | 107.9 ms | 107 ms | 1023.9 MiB |
| seek, 1 thread | 106.4 ms | 106 ms | 1023.9 MiB |
| GNU grep -rnF (C locale) | 457.9 ms | 458 ms | 3.7 MiB |
| GNU grep -rnF (UTF-8 locale) | 457.3 ms | 457 ms | 4.3 MiB |
| ripgrep -nF, all cores | 108.9 ms | 110 ms | 1029.7 MiB |
| ripgrep -nF, 1 thread | 109.0 ms | 108 ms | 1029.6 MiB |

### one 1 GiB file, a rare word: `PyErr_SetString` in big (16 lines)

| program | time | CPU time | memory |
|---|---:|---:|---:|
| seek (assembly), all cores | 135.6 ms | 136 ms | 1023.9 MiB |
| seek, 1 thread | 135.6 ms | 135 ms | 1023.9 MiB |
| GNU grep -rnF (C locale) | 481.7 ms | 482 ms | 3.7 MiB |
| GNU grep -rnF (UTF-8 locale) | 481.3 ms | 481 ms | 4.4 MiB |
| ripgrep -nF, all cores | 146.9 ms | 148 ms | 1029.6 MiB |
| ripgrep -nF, 1 thread | 146.6 ms | 147 ms | 1029.7 MiB |

### one 1 GiB file, ignoring case: `-i pyerr_setstring` in big (16 lines)

| program | time | CPU time | memory |
|---|---:|---:|---:|
| seek (assembly), all cores | 142.6 ms | 142 ms | 1023.9 MiB |
| seek, 1 thread | 141.7 ms | 141 ms | 1023.9 MiB |
| GNU grep -rnF (C locale) | 532.9 ms | 534 ms | 3.8 MiB |
| GNU grep -rnF (UTF-8 locale) | 752.9 ms | 753 ms | 4.5 MiB |
| ripgrep -nF, all cores | 175.0 ms | 175 ms | 1029.9 MiB |
| ripgrep -nF, 1 thread | 175.1 ms | 175 ms | 1029.8 MiB |
