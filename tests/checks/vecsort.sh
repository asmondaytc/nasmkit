echo "== vec_sort"
out=$(python3 -I tests/vecsort_model.py tests/build/vecsort_test 2>&1) && ok "$out" || bad "vec_sort" "$out"
out=$(python3 -I tests/sort_model.py tests/build/sort_test 2>&1) && ok "$out" || bad "vec_sort / vec_sort_unstable" "$out"
