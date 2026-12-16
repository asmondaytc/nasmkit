# bench: assembly vs C++ vs Python

The duplicate finder (apps/dupes, report mode) in assembly, C++ and Python,
plus start-up and hash-speed micro-benchmarks. `make bench` (about 2
minutes, 2.4 GB of test data in /dev/shm, removed afterwards) writes
`results/RESULTS.md`. The analysis is in
`docs/09 Reference/Benchmark - Assembly, C++ and Python.md`.

    python3 bench/run.py             full run
    python3 bench/run.py --quick     fewer repetitions
    python3 bench/run.py --check     build and compare answers only (make test)

Needs g++ and the OpenSSL headers (libssl-dev).
