echo "== threads (thread.inc)"
T=tests/build/thread_test
out=$(timeout 60 $T basic 2>&1); [[ "$out" == $'results 280, atomic 800000, mutex 800000, cas 800000\ntrylock free 1, then taken 0' ]] \
  && ok "threads: 8 threads, results back; atomic, mutex and compare-and-swap counts exact; trylock" || bad "threads basic" "$out"
out=$(timeout 60 $T many 2>&1); [[ "$out" == "300 threads, results sum 44850" ]] && ok "threads: 300 threads started and joined" || bad "threads many" "$out"
out=$(timeout 60 $T heap 2>&1); [[ "$out" == "heap: 8 threads x 40000 operations, 0 errors" ]] && ok "threads: the heap from 8 threads at once (blocks filled and checked)" || bad "threads heap" "$out"
out=$(NK_HEAP_DEBUG=1 timeout 60 $T heap 2>&1 | tail -1); [[ "$out" == "heap: 8 threads x 40000 operations, 0 errors" ]] && ok "threads: the same with NK_HEAP_DEBUG=1" || bad "threads heap debug" "$out"
out=$(timeout 60 $T sort 2>&1); [[ "$out" == "sort: 8 threads x 20000 numbers, 0 errors" ]] && ok "threads: vec_sort in 8 threads at once" || bad "threads sort" "$out"
out=$(timeout 60 $T pfor 2>&1); [[ $(grep -c ": 0 wrong" <<< "$out") -eq 7 ]] && ok "parallel_for: every index exactly once (0, 1, 7, 100000 items; 1, 3, all CPUs, more threads than items)" || bad "parallel_for" "$out"
out=$(timeout 60 $T print | python3 -I -c '
import re, sys
lines = sys.stdin.read().split("\n")[:-1]
print(len(lines), all(re.fullmatch(r"line from thread [0-7] number \d+ of the test, padded to be longer: \.{12}", l) for l in lines))')
[[ "$out" == "16000 True" ]] && ok "threads: print from 8 threads, no line mixed" || bad "threads print" "$out"
out=$(timeout 20 $T overflow 2>&1); rc=$?
[[ $rc -eq 139 && "$out" == *"at thread_test.asm:"*" in deep"* ]] && ok "threads: a stack overflow in a thread is reported (its guard page and signal stack)" || bad "thread overflow" "rc=$rc $out"
out=$(timeout 20 $T crash 2>&1); [[ "$out" == *"address 0x0"*"in nullread"* ]] && ok "threads: a crash in a thread is reported at its line" || bad "thread crash" "$out"
out=$(timeout 20 $T abi 2>&1); [[ "$out" == "abi: callee-saved registers kept" ]] && ok "threads: callee-saved registers kept" || bad "thread abi" "$out"
out=$(timeout 60 $T queue 2>&1); [[ "$out" == "queue: 300000 items, sum 45000150000, then 0" ]] && ok "queue: 1 producer, 6 consumers that wait, 300000 items each taken exactly once; finished = 0" || bad "queue" "$out"
out=$(timeout 60 $T feed 2>&1); [[ "$out" == "feed: 8 threads, 200000 items, sum 20000100000" ]] && ok "queue: items that push items (8 threads) end when all work is done" || bad "queue feed" "$out"
